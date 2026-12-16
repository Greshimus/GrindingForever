-- Ring planner (zone rings, owner 2026-12-04): in a zone with a Zone ring (ZoneRings.lua) the step list follows the ring.
-- GF joins at the Hub nearest the player, picks the direction round the ring that reaches the most of the player's own
-- quest work soonest, and walks each Petal's Stops in the ring's order with only what the player's quests need there
-- (Stops with nothing are passed by), back to the Hub after each Petal. Each Petal is one trip of the plan ("Durotar
-- ring"), so the planner's order-holding model (QuestPlan.lua, Stage 2) holds the ring between plans. Zones without
-- ring data are planned as before. Lives in its own file: QuestPlan.lua is close to Lua 5.1's limit of 200 locals.
--
-- The Hub rules (ticket 05): the ring is the only order. GF plans the ring afresh only back at a Hub (the Petal done,
-- sent home, or quests handed in or picked up there) or on Fresh Steps (at once, from the nearest Hub). Everyday play
-- never moves it: kills (also for other quests), gathering, a quest picked up (its steps join their Stop), objectives
-- finishing out of order (that Stop is passed by), side trips, deaths, level-ups and reloads (the place on the ring is
-- kept in the character's saved settings). A Petal heads home when the bags are nearly full or the gear nearly broken,
-- never for food, water, ammo or reagents. After a detour the player rejoins at the nearest Stop going the same way.
local _, ns = ...
local P, E = ns.QuestPlan, ns.Forever
if not (P and E) then return end

local R = {}
ns.RingPlan = R
local format, sort, huge = string.format, table.sort, math.huge
local STOP_SECONDS, SPREAD_YARDS = 20, 1000
-- In a Hub: within this of its spot. Gear nearly broken: an item at this share of its durability or less.
local HUB_YARDS, GEAR_LOW = 120, 0.2
local KIND_ORDER = {turnin = 1, accept = 2, objective = 3}
local ACTION = {accept = 'pickup', turnin = 'turnin'}

-- The player's own faction's rings (ticket 17): a zone may have a Horde ring (ZoneRings) and an Alliance ring
-- (AllianceZoneRings), both keyed by uiMapID.
local function rings()
    local s = E.state
    local all = type(s) == 'table' and s.faction == 'Alliance' and ns.AllianceZoneRings or ns.ZoneRings
    return type(all) == 'table' and all or nil
end
-- The player's faction's rings by map, or nil (the Road to 60 walks them, QuestRoadmap.lua).
R.Rings = rings
function R.Has(mapID)
    local all = rings()
    local ring = all and mapID and all[mapID]
    return type(ring) == 'table' and type(ring.hubs) == 'table' and ring.hubs[1] ~= nil
end
-- The ring that carries a zone's Petals when the zone has no Hub for the faction (zone-rings 25, decision 2b: Horde
-- Alterac's are Tarren Mill's, on the Hillsbrad ring), or the ring a Capital is a Hub of (zone-rings 27: Orgrimmar on
-- the Durotar ring), else the zone itself.
local capitalRing = setmetatable({}, {__mode = 'k'})   -- rings table -> {[capital map] = ring map}
function R.HostMap(mapID)
    local all = rings()
    if not (all and mapID) then return mapID end
    local ring = all[mapID]
    if type(ring) == 'table' then return ring.host or mapID end
    local byCapital = capitalRing[all]
    if not byCapital then
        byCapital = {}
        for map, r in pairs(all) do
            for _, h in ipairs(type(r) == 'table' and r.hubs or {}) do
                if h.capital and h.m then byCapital[h.m] = map end
            end
        end
        capitalRing[all] = byCapital
    end
    return byCapital[mapID] or mapID
end
local function yards(a, b)
    local p, q = P.World(a), P.World(b)
    if p and q and p[1] == q[1] then return math.sqrt((p[2] - q[2]) ^ 2 + (p[3] - q[3]) ^ 2) end
end
local function spot(mapID, x, y, name) return {mapID = mapID, x = x, y = y, name = name} end
-- A Hub's spot (kept on the Hub): a Capital Hub stands on its own map (zone-rings 27), every other Hub on its ring's.
function R.HubSpot(h, mapID)
    h._spot = h._spot or spot(h.m or mapID, h.x, h.y, h.name)
    return h._spot
end
local function questFacts(q) local data = ns.ForeverQuestData return data and data.quests and data.quests[q] end
local function has(list, q)
    for _, v in ipairs(list or {}) do if v == q then return true end end
    return false
end
local function stopHas(work, q, action)
    for _, w in ipairs(work or {}) do
        if w[1] == q and (action and w[2] == action or not action and w[2] ~= 'pickup' and w[2] ~= 'turnin') then return true end
    end
    return false
end

-- Every place of the ring: each Hub, and each Stop of each Petal, with its spot.
local function places(mapID, ring)
    local list = {}
    for hi, h in ipairs(ring.hubs) do
        list[#list + 1] = {hub = hi, loc = R.HubSpot(h, mapID)}
        for pi, petal in ipairs(h.petals or {}) do
            for si, st in ipairs(petal.stops or {}) do
                st._spot = st._spot or spot(st.m or mapID, st.x, st.y)   -- m: a Stop on another zone's map (zone-rings 25)
                list[#list + 1] = {hub = hi, petal = pi, stop = si, loc = st._spot, work = st.work}
            end
        end
    end
    return list
end
-- The place a step belongs to: where the ring lists that quest's action (the nearest such place), else the nearest place.
local function placeOf(row, loc, list, ring)
    local q, action = row.quest, ACTION[row.kind]
    local best, bestD, any, anyD
    for _, p in ipairs(list) do
        local d = yards(loc, p.loc) or huge
        local match
        if p.stop then match = stopHas(p.work, q, action)
        else
            local h = ring.hubs[p.hub]
            -- A named Seed's source standing right at the Hub is the Hub's own pickup work (zone-rings 28).
            match = action == 'pickup' and (has(h.pickup, q) or stopHas(h.work, q, 'pickup')) or action == 'turnin' and has(h.turnin, q)
                or not action and stopHas(h.work, q)
        end
        if match and (not bestD or d < bestD) then best, bestD = p, d end
        if not anyD or d < anyD then any, anyD = p, d end
    end
    return best or any
end
local function byKind(list)
    sort(list, function(a, b)
        local ka, kb = KIND_ORDER[a.row.kind] or 4, KIND_ORDER[b.row.kind] or 4
        if ka ~= kb then return ka < kb end
        -- Steps sharing a Spot keep one order wherever the player stands (zone-rings 27: a hunting ground holds many
        -- quests); Main.lua's order (a.index) depends on the player's position, so it only breaks ties within a quest.
        local qa, qb = tonumber(a.row.quest) or 0, tonumber(b.row.quest) or 0
        if qa ~= qb then return qa < qb end
        return a.index < b.index
    end)
    local out = {}
    for i, e in ipairs(list) do out[i] = e.st end
    return out
end

-- The ring walked one way round from Hub `join`: its parts (one per Petal with work, the Hub's own steps leading the
-- Hub's first part), and how soon the work comes ("the most work soonest": each step counts less the farther along).
-- With `from` (a Petal, and a Stop on it), the walk starts there instead: the rest of that Petal, back to its Hub (its
-- own steps then), on round the ring, and last the Petals (and Stops) behind the starting point.
local function order(i, count, dir) return dir == 1 and i or count + 1 - i end
local function walk(ring, slots, join, dir, start, from)
    local n, parts, score = #ring.hubs, {}, 0
    local cum = start and yards(start, ring.hubs[join]._spot) or 0
    local prev
    for k = 0, from and n or n - 1 do
        local hi = (join - 1 + dir * k) % n + 1
        local h = ring.hubs[hi]
        if prev and prev ~= h then cum = cum + (yards(prev._spot, h._spot) or 0) end
        prev = h
        local hubSteps = k < n and slots[hi] and slots[hi].hub or {}
        local petals = h.petals or {}
        local m0, m1 = 1, #petals
        local onJoin = from and (k == 0 or k == n)
        local fromAt = onJoin and from.petal and petals[from.petal] and order(from.petal, #petals, dir)
        if fromAt and k == 0 then m0 = fromAt elseif fromAt and k == n then m1 = fromAt elseif k == n then m1 = 0 end
        local trailing = from and k == 0
        local first = true
        for m = m0, m1 do
            local pi = order(m, #petals, dir)
            local petal = petals[pi]
            local steps = {}
            local count = #petal.stops
            local c0, c1 = 1, count
            if onJoin and pi == from.petal and from.stop then
                if k == 0 then c0 = order(from.stop, count, dir) else c1 = order(from.stop, count, dir) - 1 end
            elseif onJoin and pi == from.petal and k == n then c1 = 0 end
            for c = c0, c1 do
                local si = order(c, count, dir)
                local here = slots[hi] and slots[hi][pi] and slots[hi][pi][si]
                for _, st in ipairs(here or {}) do steps[#steps + 1] = st end
            end
            if #steps > 0 then
                local route = {}
                if first and not trailing then for _, st in ipairs(hubSteps) do route[#route + 1] = st end end
                for _, st in ipairs(steps) do route[#route + 1] = st end
                if first and trailing then for _, st in ipairs(hubSteps) do route[#route + 1] = st end end
                local reach = cum + (petal.yards or 0) / 2
                score = score + #route / (1 + reach / SPREAD_YARDS)
                parts[#parts + 1] = {hub = hi, petal = pi, route = route, yards = petal.yards or 0, at = cum}
                cum = cum + (petal.yards or 0)
                first = false
            end
        end
        if first and #hubSteps > 0 then
            local route = {}
            for _, st in ipairs(hubSteps) do route[#route + 1] = st end
            score = score + #route / (1 + cum / SPREAD_YARDS)
            parts[#parts + 1] = {hub = hi, route = route, yards = 0, at = cum}
        end
    end
    return parts, score
end
-- Where a (Hub, Petal) comes along a walk: later Petals rank higher; Petals behind the starting point come last.
local function rank(ring, w, hi, pi)
    local n = #ring.hubs
    local k = ((hi - w.join) * w.dir) % n
    local petals = ring.hubs[hi].petals or {}
    local m = pi and petals[pi] and order(pi, #petals, w.dir) or 0
    local fromAt = w.from and w.from.petal and order(w.from.petal, #petals, w.dir)
    if k == 0 and fromAt and m < fromAt then k = n end
    return k * 1000 + m
end

-- QuestPlan's routeBlock for a zone with a ring: the block's route is the whole ring pass, cut into Petals later
-- (R.Explode). Returns false when the zone has no ring, so the usual loop runs.
function R.Route(block, start, speed, faction)
    local all = rings()
    local ring = all and all[block.mapID]
    if not (ring and R.Has(block.mapID)) or block.bagRun then return false end
    local mapID = block.mapID
    local list = places(mapID, ring)
    -- Which Hub or Stop holds each of the player's steps; Hub steps hand in first, then pick up.
    local raw = {}
    for index, st in ipairs(block.stops) do
        local p = type(st.loc) == 'table' and placeOf(st.row, st.loc, list, ring)
        if p then
            raw[p.hub] = raw[p.hub] or {hub = {}}
            local key = p.stop and (p.petal .. ':' .. p.stop) or 'hub'
            raw[p.hub][key] = raw[p.hub][key] or {}
            local into = raw[p.hub][key]
            into[#into + 1] = {st = st, row = st.row, index = index}
            st.ringPlace = {hub = p.hub, petal = p.petal, stop = p.stop}
        end
    end
    local slots = {}
    for hi, groups in pairs(raw) do
        slots[hi] = {hub = byKind(groups.hub)}
        for key, entries in pairs(groups) do
            local pi, si = key:match('^(%d+):(%d+)$')
            if pi then
                pi, si = tonumber(pi), tonumber(si)
                slots[hi][pi] = slots[hi][pi] or {}
                slots[hi][pi][si] = byKind(entries)
            end
        end
    end
    -- Join at the Hub nearest the player (or where the trip before this one ends), and go the way round that reaches the
    -- most work soonest. After a /reload or relog: the Petal under way, the same way round. After a detour: the nearest
    -- Stop with work, the same way round.
    local join, joinD = 1, nil
    if start then
        for hi, h in ipairs(ring.hubs) do
            local d = yards(start, h._spot)
            if d and (not joinD or d < joinD) then join, joinD = hi, d end
        end
        -- From another continent (a capital across the sea, ticket 07): the Hub soonest reached by boat or zeppelin.
        if not joinD then
            for hi, h in ipairs(ring.hubs) do
                local t = P.TravelSeconds(start, h._spot, speed, faction)
                if t and (not joinD or t < joinD) then join, joinD = hi, t end
            end
        end
    end
    local keep = R.from and R.from.map == mapID and R.from or nil
    local dir, from, parts = 1, nil, nil
    if keep and keep.mode == 'resume' and ring.hubs[keep.hub] then
        join, dir, from = keep.hub, keep.dir, keep.petal and {petal = keep.petal} or nil
    elseif keep and start then
        dir = keep.dir
        local best, bestD
        for _, p in ipairs(list) do
            local here = slots[p.hub] and (p.stop and slots[p.hub][p.petal] and slots[p.hub][p.petal][p.stop] or not p.stop and slots[p.hub].hub)
            local d = here and here[1] and yards(start, p.loc)
            if d and (not bestD or d < bestD) then best, bestD = p, d end
        end
        if best then join, from = best.hub, best.stop and {petal = best.petal, stop = best.stop} or nil end
    end
    if keep then parts = walk(ring, slots, join, dir, start, from)
    else
        local score, back, backScore
        parts, score = walk(ring, slots, join, 1, start)
        back, backScore = walk(ring, slots, join, -1, start)
        if backScore > score then parts, dir = back, -1 end
    end
    if not parts[1] then return false end
    speed = speed or 7
    local route, travel, from = {}, 0, start
    for _, part in ipairs(parts) do
        local h = ring.hubs[part.hub]
        local leg = from and (P.TravelSeconds(from, h._spot, speed, faction) or (yards(from, h._spot) or 0) / speed) or 0
        part.travel = leg + part.yards / speed
        travel = travel + part.travel
        from = h._spot
        for _, st in ipairs(part.route) do route[#route + 1] = st end
    end
    block.route, block.travel, block.last = route, travel, from
    block.minutes = (travel + block.work) / 60
    block.ringParts, block.ringData, block.ringName = parts, ring, format('%s ring', ring.zone or block.zone or 'Zone')
    block.ringWalk = {join = join, dir = dir, from = from}
    return true
end

-- A ring trip's name: "Durotar ring", or at a Capital Hub "Orgrimmar · Durotar ring" (zone-rings 27), so the player
-- sees where the quest comes from.
function R.TripName(h, ringName)
    if type(h) == 'table' and h.capital and h.name then return format('%s \194\183 %s', h.name, ringName) end
    return ringName
end
-- Each ring block becomes one trip per Petal (in ring order, back to back), so the step list's "Now" is the current
-- Petal, its last step the return to the Hub, and the plan's order holds Petal by Petal.
function R.Explode(blocks)
    local out = {}
    for _, b in ipairs(blocks) do
        if b.ringParts and b.route and #b.route > 0 then
            local marker = {}
            for _, part in ipairs(b.ringParts) do
                local h = b.ringData.hubs[part.hub]
                local nb = {mapID = b.mapID, zone = R.TripName(h, b.ringName), stops = {}, work = 0, quests = {}, xp = 0, gold = 0,
                    upgrades = {}, route = part.route, hub = h._spot, last = h._spot, ringHub = h.name, ringPetal = part.petal,
                    siblingOf = marker, returns = {}, ringHubIndex = part.hub, ringData = b.ringData, ringWalk = b.ringWalk,
                    ringName = b.ringName, ringRank = rank(b.ringData, b.ringWalk, part.hub, part.petal), handIn = b.handIn}
                local returns = 0
                for _, st in ipairs(part.route) do
                    local q = st.row.quest
                    nb.stops[#nb.stops + 1] = st
                    nb.work = nb.work + (st.work or 0)
                    if not nb.quests[q] then
                        nb.quests[q] = true
                        local qv = st.quest or {}
                        nb.xp, nb.gold = nb.xp + (qv.xp or 0), nb.gold + (qv.gold or 0)
                    end
                    -- Quests handed in back at this Hub when the Petal is done.
                    if st.row.kind == 'objective' and not nb.returns[q] and has(h.turnin, q) then nb.returns[q], returns = true, returns + 1 end
                end
                nb.travel = part.travel or 0
                nb.minutes = (nb.travel + nb.work + returns * STOP_SECONDS) / 60
                out[#out + 1] = nb
            end
        else
            out[#out + 1] = b
        end
    end
    return out
end

-- The one-line flight-path mention under a Hub's heading (ticket 10): a flight master at this Hub whose flight path
-- the character lacks (P.FlightErrand, measured from the Hub, not the player). Never a step. Kept per Hub until the
-- known flight paths change.
local flightMemo = {}
function R.FlightLine(spotAt, key, s)
    s = s or E.state
    if type(s) ~= 'table' or type(spotAt) ~= 'table' or not P.FlightErrand then return nil end
    local stamp = format('%s:%s:%s', tostring(P.flightStamp), tostring(s.faction), tostring(s.race))
    local memo = flightMemo[key]
    if memo and memo.stamp == stamp then return memo.line or nil end
    local here = setmetatable({position = spotAt}, {__index = s})
    local ok, errand = pcall(P.FlightErrand, here)
    local line = false
    if ok and errand then
        local name = (tostring(errand.title or ''):gsub('^Get the flight path: ', ''))
        line = format('Flight path here (%s): you don\'t have it yet.', name)
    end
    flightMemo[key] = {stamp = stamp, line = line}
    return line or nil
end

-- The ring Petal under way, for the step list's card (GroupedSteps.lua): nil unless the plan just applied is on a ring.
-- places[row id] = 'hub' or 'stop' (where the ring put that step), petal = the Petal's name ("Out to <petal>"), flight =
-- the Hub's flight-path line or nil.
function R.Now()
    local trips, last = P.trips, P.last
    local b = trips and last and last.blocks and last.blocks[1]
    if not (b and b.ringHub and b.quests) then return nil end
    local places = {}
    for _, st in ipairs(b.route or {}) do
        if st.row and st.row.id ~= nil and st.ringPlace then places[st.row.id] = st.ringPlace.stop and 'stop' or 'hub' end
    end
    local ring, hi = b.ringData, b.ringHubIndex
    local h = ring and hi and ring.hubs[hi]
    local petal = h and b.ringPetal and h.petals and h.petals[b.ringPetal]
    local name = petal and type(petal.name) == 'string' and petal.name ~= '' and petal.name or nil
    -- The Training nudge (crafting plan ticket 09) goes first under every Hub heading, above the flight-path line.
    local flight = R.FlightLine(b.hub, format('%d:%s', b.mapID, b.ringHub))
    local T = ns.TrainingErrands
    local live = T and T.Current()
    if live then flight = T.HeadingNote(T.NudgeLines(live), flight) end
    -- A named Seed source on this Petal that seldom drops its item: one line under its heading (zone-rings 28, Q2).
    local hint = R.SeedHint(ring, hi, b.ringPetal, E.state) or nil
    return {key = format('%d:%s:%s', b.mapID, b.ringHub, tostring(b.ringPetal or 0)), name = b.zone, hub = b.ringHub,
        anchor = b.hub, quests = b.quests, places = places, petal = name, flight = flight, hint = hint}
end

-- ---------------------------------------------------------------- the Hub rules (ticket 05)
-- The Hub of the ring the player stands in, or nil.
-- A Capital Hub (zone-rings 27) is anywhere on the capital's own map.
function R.HubAt(pos)
    local all = rings()
    local map = type(pos) == 'table' and pos.mapID and R.HostMap(pos.mapID)
    local ring = all and map and all[map]
    if not (ring and R.Has(map)) then return nil end
    for _, h in ipairs(ring.hubs) do
        if h.m then
            if h.m == pos.mapID then return h.name end
        else
            local d = map == pos.mapID and yards(pos, spot(map, h.x, h.y))
            if d and d <= HUB_YARDS then return h.name end
        end
    end
end
local function gearLow()
    if type(GetInventoryItemDurability) ~= 'function' then return false end
    for slot = 1, 18 do
        local ok, cur, most = pcall(GetInventoryItemDurability, slot)
        if ok and type(cur) == 'number' and type(most) == 'number' and most > 0 and cur / most <= GEAR_LOW then return true end
    end
    return false
end
-- Why the Petal under way heads home now: 'bags' (nearly full) or 'gear' (nearly broken); nil in a Hub or off a ring.
-- Food, water, ammo and reagents never count (owner, 2026-12-04: GF doesn't nag about things the player doesn't track).
function R.Home(s, b)
    if not (b and b.ringHub) or R.HubAt(s and s.position) then return nil end
    local bags = P.BagState()
    if bags and bags.low then return 'bags' end
    if gearLow() then return 'gear' end
end
local function key(rows)
    local ids = {}
    for _, row in ipairs(rows) do ids[#ids + 1] = tostring(row.id) end
    sort(ids)
    return table.concat(ids, ',')
end
-- Kept with the order held (P.locked.ring): the Hub it was planned at (while the player is still there), and from
-- which quest log. A refit in a Hub (a side trip mid-Petal) is not a plan made there.
function R.Lock(plan, rows, s)
    local b = plan and plan.blocks and plan.blocks[1]
    if not (b and b.ringHub) then return nil end
    local here, old = R.HubAt(s and s.position), P.locked and P.locked.ring
    -- The Class trips already weighed (ticket 19); a refit keeps the plan's own set.
    local due = plan.refitted and old and old.due or not plan.refitted and R.DueSet(rows, s) or {}
    return {hub = (not plan.refitted or old and old.hub == here) and here or nil, key = key(rows), due = due}
end
-- Stage 2's decision on a ring (QuestPlan.lua, S2.decision): nil when the order held is not a ring's, 'dungeon' after a
-- dungeon run, 'hub' to plan afresh in a Hub (back with the Petal done or sent home; or, still in the Hub the plan was
-- made in, quests handed in or picked up there), else false (the order holds: nothing else moves it).
function R.Decide(lock, rows, s)
    local first = lock and lock.plan and lock.plan.blocks[1]
    if not (first and first.ringHub) then return nil end
    if (P.clears or 0) ~= lock.clears then return 'dungeon' end
    -- The Petal lock moved this pass (zone-rings 26): the new Petal leads at once, wherever the player is.
    if R.relock then
        R.relock = nil
        local l = R.CurrentLock()
        if l and not (first.mapID == l.map and first.ringHubIndex == l.hub and first.ringPetal == l.petal) then return 'lock' end
    end
    local leave = R.Leave(lock, rows)
    if leave then return leave end
    local r = lock.ring or {}
    lock.ring = r
    if R.Home(s, first) then r.home = true end
    local hub = R.HubAt(s and s.position)
    if not hub or R.HostMap(s.position.mapID) ~= first.mapID then return false end
    -- A Class trip came due: leave the ring here (ticket 19). A due dungeon never does (zone-rings 31).
    if R.DueElsewhere(lock, rows, s, r.due) then return 'hub' end
    local now = key(rows)
    if r.hub == hub and r.key == now then return false end
    local done = true
    for _, row in ipairs(rows) do if row.kind == 'objective' and first.quests[row.quest] then done = false break end end
    if r.home or done or r.hub == hub then return 'hub' end
    return false
end
-- Questing on the ring under way is never "questing elsewhere", whichever Petal the quest is on; nor is questing inside
-- a dungeon (ticket 16): its steps are on top while there, and the order under way waits for the player to come out.
function R.Within(journey, s)
    if journey ~= nil and R.Inside(s) then return true end
    -- A Holiday's trip spans the world: its quests are the trip under way wherever they are (holiday rings ticket 05).
    local first = journey and journey.lock and journey.lock.plan and journey.lock.plan.blocks[1]
    if first and first.holiday then return true end
    return journey ~= nil and journey.ring ~= nil and type(s) == 'table' and type(s.position) == 'table' and R.HostMap(s.position.mapID) == journey.ring
end
-- The trip under way: the plan's first, or the one after the hand-ins that go first (R.HereHandIns).
function R.UnderWay(plan)
    local b = plan and plan.blocks and plan.blocks[1]
    return b and b.hereHandIns and plan.blocks[2] or b
end
-- The order held is planned afresh only for the hand-ins that go first (why 'here'), with no Petal lock to say which
-- ring: the zone of the trip under way, which goes on where it was.
local function ringGoingOn(why, lock)
    if why == 'here' and not (lock and not lock.done) then return P.locked and P.locked.plan and P.locked.plan.leadMap end
end
-- Before a plan from scratch: where on the ring to start (R.Route reads R.from). A new session in the ring's zone
-- resumes the Petal under way; any other plan from scratch, except at a Hub, rejoins at the nearest Stop going the
-- same way round.
function R.Prepare(why, s)
    R.from, R.why = nil, why
    -- A Holiday over (holiday rings ticket 06): back to the Hub left and the Petal it was about to do, once.
    local back = why == 'return' and E.db and E.db.holidayReturn
    if type(back) == 'table' and back.map and back.hub then
        R.from = {mode = 'resume', map = back.map, hub = back.hub, petal = back.petal, dir = back.dir or 1, returning = true}
        E.db.holidayReturn, E.db.holidayBack = nil, {map = back.map, hub = back.hub}
        return
    end
    local saved = E.db and E.db.ringPlace
    -- Locked into a Petal (zone-rings 26): every plan resumes it, a Hub return mid-Petal (bags, gear) included. With the
    -- Petal finished: back at a Hub the ring is planned from there as before, anywhere else it rejoins that ring at
    -- the nearest Stop with work.
    local lock = R.CurrentLock()
    local going = ringGoingOn(why, lock)
    if going and type(saved) == 'table' and saved.map == going then
        R.from = {mode = 'resume', map = going, hub = saved.hub, petal = saved.petal, dir = saved.dir or 1}
        return
    end
    if lock and not (lock.done and why == 'hub') then
        local dir = type(saved) == 'table' and saved.map == lock.map and saved.dir or 1
        if lock.done then R.from = {mode = 'rejoin', map = lock.map, dir = dir}
        else R.from = {mode = 'resume', map = lock.map, hub = lock.hub, petal = lock.petal, dir = dir} end
        return
    end
    if type(saved) ~= 'table' or why == 'hub' or not saved.map or not saved.dir then return end
    local here = s and s.position and s.position.mapID
    if why == 'start' then
        if here == saved.map then R.from = {mode = 'resume', map = saved.map, hub = saved.hub, petal = saved.petal, dir = saved.dir} end
    else
        R.from = {mode = 'rejoin', map = saved.map, dir = saved.dir}
    end
end
-- After each plan: the place on the ring is kept (the character's saved settings), for a /reload, relog or detour.
function R.Hold(plan)
    R.from = nil
    -- Handing in on the way (R.HereHandIns): the ring after it is the ring under way.
    local b = R.UnderWay(plan)
    if b and plan.blocks[1] ~= b then
        if P.journey then P.journey.ring = plan.leadMap end
        if b.mapID ~= plan.leadMap then return end -- those hand-ins were the ring's last work: its place stays
    end
    if not (b and b.ringHub and b.ringWalk) then return end
    if E.db then E.db.ringPlace = {map = b.mapID, hub = b.ringHubIndex, petal = b.ringPetal, dir = b.ringWalk.dir} end
    if P.journey then P.journey.ring = b.mapID end
end
-- The ring the player is on, for a plan from scratch (QuestPlan's P.Build): the index in `blocks` of the ring of the
-- Petal locked into, or of the last one finished (zone-rings 26), wherever the player stands or quests: questing
-- elsewhere then points back to it. With no lock yet (zone-rings 24): the Zone ring of the zone the player stands in,
-- else the ring of the saved place (E.db.ringPlace, kept after every plan), and questing in a zone off the plan
-- ('elsewhere') follows that zone when it's worth it (by score). Never a bag run. A ring with no Petal for the player
-- at their level has no block at all (zone-rings 27: rings never finish, Petals do). nil: on no ring, and the next
-- place is chosen by score.
-- A trip whose only steps are Pick-one rows: unpicked versions are no work of a ring (zone-rings 32, Q2), so such a ring
-- is done (it never leads, the Band ranks it as having nothing at the player's level, Completionist calls it done).
local function onlyPicks(b)
    local any = false
    for _, st in ipairs(b and b.stops or {}) do
        if st.row and not st.row.pickOne then return false end
        any = any or st.row ~= nil
    end
    return any
end
function R.Current(blocks, s)
    local function find(map)
        if not map then return nil end
        for i, b in ipairs(blocks or {}) do
            if b.ring and b.mapID == map and not b.bagRun and not onlyPicks(b) then return i end
        end
    end
    -- The Petal lock decides first (zone-rings 26): the ring of the Petal locked into, or of the last one finished,
    -- wherever the player stands or quests. The finder below is the fallback for a character with no lock yet.
    local lock = R.CurrentLock()
    local going = ringGoingOn(R.why, lock)
    if going then return find(going) end
    local locked = lock and find(lock.map)
    if locked then return locked end
    if R.why == 'elsewhere' then return nil end
    local saved = E.db and E.db.ringPlace
    local here = type(s) == 'table' and type(s.position) == 'table' and s.position.mapID or nil
    -- Standing in a zone whose Petals another ring carries (Alterac, zone-rings 25), or in a Capital (zone-rings 27),
    -- counts as that ring.
    return find(here) or find(here and R.HostMap(here)) or find(type(saved) == 'table' and saved.map or nil)
end
-- Stage 2's refit on a ring: a step new to the plan (a quest picked up, a hand-in now ready) joins the Petal and Stop
-- where its work is, in the Petal's order; the steps already listed keep their places. A hand-in at the Hub of the
-- Petal under way waits at its end (back at the Hub). Returns false when the step is not on a ring of the plan.
function R.Place(blocks, st)
    local loc = st.loc
    if R.PlaceHoliday(blocks, st) then return true end
    if R.PlaceClass(blocks, st) then return true end
    if R.ClassQuest(st.row.quest) then return false end
    local home, model = R.RingOf(st.row, loc), nil
    for _, b in ipairs(blocks) do if b.ringData and b.mapID == home then model = b break end end
    if not model then return false end
    local ring, w = model.ringData, model.ringWalk
    local p = placeOf(st.row, loc, places(model.mapID, ring), ring)
    if not p then return false end
    st.ringPlace = {hub = p.hub, petal = p.petal, stop = p.stop}
    local target, current = nil, blocks[1]
    if current and current.ringData == ring and current.ringHubIndex == p.hub and (not p.stop or current.ringPetal == p.petal) then target = current end
    for bi = 2, #blocks do
        local b = blocks[bi]
        if not target and b.ringData == ring and b.ringHubIndex == p.hub and (not p.stop or b.ringPetal == p.petal) then target = b end
    end
    local h = ring.hubs[p.hub]
    if not target then
        target = {mapID = model.mapID, zone = R.TripName(h, model.ringName), stops = {}, work = 0, quests = {}, xp = 0, gold = 0, upgrades = {},
            route = {}, hub = h._spot, last = h._spot, ringHub = h.name, ringPetal = p.petal, siblingOf = model.siblingOf, returns = {},
            ringHubIndex = p.hub, ringData = ring, ringWalk = w, ringName = model.ringName, ringRank = rank(ring, w, p.hub, p.petal), minutes = 0}
        -- In ring order among the trips after the one under way; a Petal already passed waits for the ring to come round.
        local at, lastRing = nil, 1
        for bi = 2, #blocks do
            local b = blocks[bi]
            if b.ringData == ring then
                lastRing = bi
                if not at and (b.ringRank or 0) > target.ringRank and target.ringRank > (current and current.ringRank or 0) then at = bi end
            end
        end
        table.insert(blocks, at or lastRing + 1, target)
    end
    -- Where in the trip: after the steps at Stops before it (a Hub step leads, or ends the Petal under way).
    local route, dir = target.route, w.dir
    local pos
    if not p.stop then
        if target == current then pos = #route + 1
        else
            pos = 1
            while route[pos] and route[pos].ringPlace and not route[pos].ringPlace.stop
                and (KIND_ORDER[route[pos].row.kind] or 4) <= (KIND_ORDER[st.row.kind] or 4) do pos = pos + 1 end
        end
    else
        local count = #(h.petals[p.petal].stops)
        local mine = order(p.stop, count, dir)
        pos = 1
        while route[pos] and route[pos].ringPlace and not route[pos].ringPlace.stop do pos = pos + 1 end
        for i = pos, #route do
            local op = route[i].ringPlace
            if not (op and op.stop) then break end
            if order(op.stop, count, dir) <= mine then pos = i + 1 end
        end
    end
    table.insert(route, pos, st)
    target.stops[#target.stops + 1] = st
    if target.quests then target.quests[st.row.quest] = true end
    target.minutes = (target.minutes or 0) + (st.work or 0) / 60
    if st.row.kind == 'objective' and target.returns and has(h.turnin, st.row.quest) then target.returns[st.row.quest] = true end
    return true
end
-- ---------------------------------------------------------------- leaving the ring (ticket 07)
-- Every quest a ring holds (picked up, handed in or worked at its Hubs, a Capital Hub included, and Stops).
local function questSet(mapID)
    local all = rings()
    local ring = all and mapID and all[mapID]
    if not (ring and R.Has(mapID)) then return nil end
    if ring._quests then return ring._quests end
    local set = {}
    local function add(list) for _, v in ipairs(list or {}) do set[type(v) == 'table' and v[1] or v] = true end end
    for _, h in ipairs(ring.hubs) do
        add(h.pickup) add(h.turnin) add(h.work)
        for _, petal in ipairs(h.petals or {}) do for _, st in ipairs(petal.stops or {}) do add(st.work) end end
    end
    for q in pairs(set) do if R.ClassQuest(q) then set[q] = nil end end
    ring._quests = set
    return set
end
-- The ring a step belongs to (zone-rings 25): the ring of its zone (or the ring carrying that zone's Petals) when that
-- ring lists the quest; else the ring that lists this step's action where it is done (a hand-in to a giver filed on
-- one zone's map who stands in the next zone, like Grazle on the Felwood border, within NEAR_YARDS; objectives within
-- WORK_YARDS); else its zone. A Class trip's quest stays with its zone.
local NEAR_YARDS, WORK_YARDS = 150, 400
local function lists(ring, p, q, action)
    if p.stop then return stopHas(p.work, q, action) end
    local h = ring.hubs[p.hub]
    return action == 'pickup' and has(h.pickup, q) or action == 'turnin' and has(h.turnin, q) or not action and stopHas(h.work, q)
end
function R.RingOf(row, loc)
    local map = type(loc) == 'table' and loc.mapID
    if not map then return nil end
    local home = R.HostMap(map)
    local q = type(row) == 'table' and row.quest
    if type(q) ~= 'number' or R.ClassQuest(q) then return home end
    local set = questSet(home)
    if set and set[q] then return home end
    local action, all, best, bestD = ACTION[row.kind], rings(), nil, nil
    local reach = action and NEAR_YARDS or WORK_YARDS
    for m, ring in pairs(all or {}) do
        local other = m ~= home and questSet(m)
        if other and other[q] then
            for _, p in ipairs(places(m, ring)) do
                local d = lists(ring, p, q, action) and yards(loc, p.loc)
                if d and d <= reach and (not bestD or d < bestD or d == bestD and m < best) then best, bestD = m, d end
            end
        end
    end
    return best or home
end
-- Whether a ring holds a quest's pickup (at a Hub, or a Stop on its own map).
function R.PicksUp(mapID, q)
    local all = rings()
    local ring = all and all[mapID]
    if not (ring and R.Has(mapID)) then return false end
    for _, h in ipairs(ring.hubs) do
        if has(h.pickup, q) or stopHas(h.work, q, 'pickup') then return true end
        for _, petal in ipairs(h.petals or {}) do
            for _, st in ipairs(petal.stops or {}) do if not st.m and stopHas(st.work, q, 'pickup') then return true end end
        end
    end
    return false
end
-- A quest step the ring owns (ticket zone-rings 21): its quest is picked up, handed in or worked on the ring of the zone
-- the step is in. The ring alone orders such a step: the old "a few steps away, do it now" rules
-- (Main.lua: localQuestPickup, localQuestTurnIn, starterTurnIn, localCampIntro) don't lift it above the ring.
function R.Holds(row)
    local d = type(row) == 'table' and type(row.quest) == 'number' and row.destination
    local set = type(d) == 'table' and questSet(R.RingOf(row, d))
    return set and set[row.quest] == true or false
end
-- Leaving the ring (zone-rings 27, owner 2026-12-11: rings never finish, Petals do): one question, does this ring still
-- have a Petal for the player at their level right now? The steps planned are the player's own (their quests, and
-- the pickups they can take at their level: Main.lua leaves out those above it), so 'loop' when none of them is on the
-- ring. Completionist the same. A Pick-one row is no Petal work (zone-rings 32).
function R.Leave(lock, rows)
    local first = lock.plan.blocks[1]
    local set = questSet(first.mapID)
    for _, row in ipairs(rows) do
        if type(row.quest) == 'number' and not row.pickOne and (set and set[row.quest] or first.quests and first.quests[row.quest]) then return nil end
    end
    return 'loop'
end
-- ---------------------------------------------------------------- the Petal lock (zone-rings 26)
-- The player is locked into a Petal once they hold half or more of its available quests (in the log, or offered to
-- pick up at their level) and make progress on one of them (a kill, loot or use counted) at one of its Stops. The
-- ring the player is on is the ring of that Petal, or of the last Petal they finished (E.db.petalLock, done = true).
-- Handing in at another ring's Hub, flights, Trips, reloads and Capital visits leave it as it is; locking into
-- another Petal moves it (owner: GF reads intent, no button).
local NONE = {}
local function petalQuests(petal)
    if petal._quests then return petal._quests end
    local set = {}
    for _, st in ipairs(petal.stops or NONE) do
        for _, w in ipairs(st.work or NONE) do
            -- A named Seed's pickup at its Stop counts too (zone-rings 28): it is that Petal's quest.
            local seed = w[2] == 'pickup' and R.SeedOf(w[1])
            if (seed or w[2] ~= 'pickup' and w[2] ~= 'turnin') and not R.ClassQuest(w[1]) then set[w[1]] = true end
        end
    end
    petal._quests = set
    return set
end
-- A Petal's identity across ring rebuilds (an addon update renumbers Hubs and Petals): its Hub and first Stop.
local function petalKey(h, petal)
    local st = petal.stops and petal.stops[1]
    return format('%s|%s,%s', tostring(h.name), tostring(st and st.x), tostring(st and st.y))
end
-- The lock saved, or nil: {map, hub, petal, key, done}. A lock whose Petal can't be found again is dropped (the
-- zone-rings 24 finder takes over until the next lock).
local function currentLock()
    local lock = E.db and E.db.petalLock
    if type(lock) ~= 'table' or not lock.map then return nil end
    local all = rings()
    local ring = all and all[lock.map]
    for hi, h in ipairs(type(ring) == 'table' and ring.hubs or NONE) do
        for pi, petal in ipairs(h.petals or NONE) do
            if petalKey(h, petal) == lock.key then lock.hub, lock.petal, lock._petal = hi, pi, petal return lock end
        end
    end
    E.db.petalLock = nil
end
R.CurrentLock = currentLock
local function nearStop(pos, map, petal)
    for _, st in ipairs(petal.stops or NONE) do
        st._spot = st._spot or spot(st.m or map, st.x, st.y)
        local d = yards(pos, st._spot)
        if d and d <= WORK_YARDS then return d end
    end
end
local function inLog(s)
    local set = {}
    for q, l in pairs(s.quests or NONE) do
        if type(l) == 'table' and (l.inLog == true or l.inLog == 1) then set[q] = true end
    end
    return set
end
-- The Petal the player shows intent for: a quest that moved is worked at one of its Stops near the player, and half
-- or more of its available quests are held. Several: the most held, then the nearest.
local function intent(s, rows, moved, held)
    local all, pos = rings(), s.position
    if not (all and type(pos) == 'table') then return nil end
    local offered = {}
    -- A Pick-one row is no version on offer: unpicked versions never count (zone-rings 32, Q2).
    for _, row in ipairs(rows or NONE) do
        if type(row) == 'table' and row.kind == 'accept' and type(row.quest) == 'number' and not row.pickOne then offered[row.quest] = true end
    end
    local best, bestShare, bestD
    for map, ring in pairs(all) do
        for hi, h in ipairs(R.Has(map) and ring.hubs or NONE) do
            for pi, petal in ipairs(h.petals or NONE) do
                local set, hit = petalQuests(petal), false
                for q in pairs(moved) do if set[q] then hit = true break end end
                local d = hit and nearStop(pos, map, petal)
                if d then
                    local have, avail = 0, 0
                    for q in pairs(set) do
                        if held[q] then have, avail = have + 1, avail + 1 elseif offered[q] then avail = avail + 1 end
                    end
                    local share = avail > 0 and have / avail or 0
                    if share >= 0.5 and (not bestShare or share > bestShare or share == bestShare and d < bestD) then
                        best, bestShare, bestD = {map = map, hub = hi, petal = pi, key = petalKey(h, petal)}, share, d
                    end
                end
            end
        end
    end
    return best
end
-- Each plan pass (QuestPlan.lua, before Stage 2 decides): `rows` are every step, the pickups offered included;
-- `moved` the quests with progress this pass. A lock that moves sets R.relock, so the order held is planned afresh.
function R.Track(s, rows, moved)
    if type(s) ~= 'table' or not E.db then return end
    local held, lock = inLog(s), currentLock()
    if lock and not lock.done then
        local any = false
        for q in pairs(petalQuests(lock._petal)) do if held[q] then any = true break end end
        if not any then lock.done = true end
    end
    if not next(moved or NONE) then return end
    local best = intent(s, rows, moved, held)
    -- The Petal under way keeps the lead until its quests are handed in or abandoned (zone-rings 05 and 26, live-audit
    -- 19): with a lock not done, or with no lock yet, the ring Petal the order leads with while any of its quests is
    -- in the log (an order made while questing elsewhere has no Petal under way). Progress on another Petal of that
    -- ring doesn't move it; a Petal on another ring does.
    if not best then return end
    if lock and not lock.done then
        if lock.map == best.map then return end
    elseif not lock and R.why ~= 'elsewhere' then
        local b = R.UnderWay(P.locked and P.locked.plan)
        if b and b.ringHub and b.mapID == best.map and not (b.ringHubIndex == best.hub and b.ringPetal == best.petal) then
            for q in pairs(b.quests or NONE) do if held[q] then return end end
        end
    end
    E.db.petalLock, R.relock = best, true
end
-- The Band's order of trips (live-audit 05 and 06; ADR 0006), sorting `list` in place: first a ring the player holds a
-- Branch to (a quest in the log that the ring lists as opening it), then rings with quests at their level (a step not
-- gray), then the other rings in questing order (the lowest quest level among the player's steps there; a gray ring is
-- still ring work), then trips on no ring. Within each, the nearest first by `travel(b)`; ties by map, then by place in
-- the list, so the order never flips. No score decides.
-- The ring data of a trip that walks a ring (not the bag trip), or nil.
local function ringOf(b, all) return b.ring and not b.bagRun and all and all[b.mapID] or nil end
-- The Band's rule over any list (the plan's trips here, the Road to 60's rings in QuestRoadmap.lua), sorting it in
-- place. `facts(x)` gives an entry's ring data (nil off every ring), whether it has work at the player's level (a quest
-- not gray), the lowest quest level of its work, its travel seconds and its map; `held` the quests that open a ring's
-- Branch (in the log; on the road, done in the visit just ended).
function R.BandOrder(list, held, facts)
    local keys = {}
    for i, x in ipairs(list) do
        local ring, atLevel, lowest, t, map = facts(x)
        local k = {group = 4, t = t or huge, level = huge, map = tonumber(map) or 0, i = i}
        if ring then
            k.group, k.level = atLevel and 2 or 3, lowest or huge
            for _, br in ipairs(ring.branches or NONE) do if held[br[1]] then k.group = 1 break end end
            -- A held Seed handing in on this ring is a Branch into it too (zone-rings 28, Q6).
            if k.group ~= 1 and R.SeedBranch then
                for q in pairs(held) do if R.SeedBranch(ring, q) then k.group = 1 break end end
            end
        end
        keys[x] = k
    end
    sort(list, function(a, b)
        local x, y = keys[a], keys[b]
        if x.group ~= y.group then return x.group < y.group end
        if x.group == 3 and x.level ~= y.level then return x.level < y.level end
        if x.t ~= y.t then return x.t < y.t end
        if x.map ~= y.map then return x.map < y.map end
        return x.i < y.i
    end)
    return list
end
local function bandOrder(list, s, travel)
    local all = rings()
    return R.BandOrder(list, inLog(s), function(b)
        local ring = ringOf(b, all)
        local atLevel, lowest = false, nil
        for _, st in ipairs(ring and b.stops or NONE) do
            -- A Pick-one row is no work at any level (zone-rings 32): unpicked versions never count.
            local row = st.row and not st.row.pickOne and st.row
            if row and row._questRisk ~= 'gray' then atLevel = true end
            local f = row and type(row.quest) == 'number' and questFacts(row.quest)
            local lv = f and tonumber(f.level or f.min_level)
            if lv and (not lowest or lv < lowest) then lowest = lv end
        end
        return ring, atLevel, lowest, travel(b), b.mapID
    end)
end
-- The next ring when the player is on none: the first in the Band's order, nearest by travel time from `start` to where
-- the ring's walk begins. Returns an index in `blocks`; with no ring's block at all, the nearest trip.
function R.Next(blocks, s, start, speed, faction)
    local function travel(b)
        local to = b.route and b.route[1] and b.route[1].loc or b.stops[1] and b.stops[1].loc
        return start and to and (P.TravelSeconds(start, to, speed, faction) or yards(start, to)) or huge
    end
    local list = {}
    for i, b in ipairs(blocks or NONE) do list[i] = b end
    local best = bandOrder(list, s, travel)[1]
    for i, b in ipairs(blocks or NONE) do if b == best then return i end end
end
-- The Band's order seen from a fixed spot (the middle of a zone, `from`): the nearest Hub of each ring, the middle of a
-- zone with no ring. Never from where the player stands, so walking about never reorders the Later trips.
local function bandFrom(list, s, from, speed, faction)
    local all = rings()
    local function secondsTo(to) return P.TravelSeconds(from, to, speed, faction) or yards(from, to) or huge end
    return bandOrder(list, s, function(b)
        if not from then return huge end
        local ring = ringOf(b, all)
        if not ring then return secondsTo({mapID = b.mapID, x = 50, y = 50}) end
        local best = huge
        for _, h in ipairs(ring.hubs or NONE) do
            local t = secondsTo(R.HubSpot(h, b.mapID))
            if t < best then best = t end
        end
        return best
    end)
end
-- In a town: within this of a step's spot (a capital: anywhere on its map).
local TOWN_YARDS = 250
R.TOWN_YARDS = TOWN_YARDS
-- ---------------------------------------------------------------- Critical quests off the ring (ticket 08)
-- A Critical quest (a dungeon breadcrumb or a step of a dungeon's quest series, QuestPlan's P.Critical) is due once
-- the character is within about DUE_LEVELS of its dungeon's lowest level (and hasn't outleveled it). On the ring under
-- way it just keeps its Stop (never dropped as gray). Elsewhere it never makes a trip of its own (zone-rings 31): near
-- its dungeon's entrance it waits for the run, further away it is ordinary work, and the due line under Later names
-- what is in hand and what is missing. Completionist stays on its ring (ticket 09). Steps inside the dungeon: ticket 16.
local DUE_LEVELS = 3
R.DUE_LEVELS = DUE_LEVELS  -- the Road to 60's dungeon lines come due by the same rule (QuestRoadmap.lua)
local CAPITAL = {[1453] = true, [1454] = true, [1455] = true, [1456] = true, [1457] = true, [1458] = true}
-- The dungeon a due Critical quest leads to, or nil.
function R.Due(q, s)
    local level = type(s) == 'table' and tonumber(s.level)
    local c = level and type(q) == 'number' and P.DungeonChains()[q]
    local d = c and c.dungeon
    if not (d and d.lo) or level < d.lo - DUE_LEVELS or (d.hi and level > d.hi) then return nil end
    return P.Critical(q, s) and d or nil
end
local function completionist() return E.db ~= nil and E.db.journey == 'Completionist' end
-- In the town of a due quest's steps: anywhere in a capital, else within TOWN_YARDS of one of them.
local function inTownOf(loc, spots)
    if type(loc) ~= 'table' then return false end
    for _, sp in ipairs(spots) do
        if CAPITAL[sp.mapID] and loc.mapID == sp.mapID then return true end
        local d = yards(sp, loc)
        if d and d <= TOWN_YARDS then return true end
    end
    return false
end
-- Class training due in a Trip's town is a stop of that Trip (zone-rings 29, Q8: CapitalVisit.lua), no longer a line.
-- Profession training due (crafting plan ticket 09) whose trainer or rank-book vendor is in that town: "Plan: train
-- Expert Tailoring at Josef Gregorian while you're in Undercity." The next city visit takes it along.
local function professionLine(spots, zone)
    local T = ns.TrainingErrands
    local live = T and T.Current()
    if not live then return nil end
    -- A rank whose trainer stands in a Capital is a stop of the Trip instead (CapitalVisit, Q8).
    local CV, due = ns.CapitalVisit, {}
    for _, d in ipairs(T.Due(live)) do
        if not (CV and CV.TakesRank(d, E.state)) then due[#due + 1] = d end
    end
    return T.TripLine(live, function(site) return inTownOf(site, spots) end, zone, due)
end
-- QuestPlan's P.Build, before routing: the due Critical quests' steps away from the ring under way (`homeMap`'s ring)
-- become one trip per zone (`make`/`add` build blocks), and the errands in their towns move onto it: every step of an
-- ordinary trip, only pickups and hand-ins from another Zone ring's trip. Mid-ring (a plan from scratch
-- away from a Hub) nothing moves: the Petal finishes first and the next Hub plans the trip (R.Decide).
local TRIP_KEYS = {stops = true, work = true, quests = true, xp = true, gold = true, upgrades = true, estimated = true}
-- Moves every step that `tripFor(st, block)` gives a trip onto that trip's block; the rest stay on their block (a copy
-- when some of its steps left). Blocks `skip` names are left alone.
local function carve(blocks, skip, tripFor, make, add)
    local out = {}
    for _, b in ipairs(blocks) do
        local rest
        if not skip(b) then
            for _, st in ipairs(b.stops) do
                local t = tripFor(st, b)
                if not (t and add(t.block, st)) then
                    if not rest then
                        rest = make(b.mapID, b.zone)
                        for k, v in pairs(b) do if not TRIP_KEYS[k] then rest[k] = v end end
                    end
                    add(rest, st)
                end
            end
            if rest and #rest.stops == #b.stops then rest = b end
        else
            rest = b
        end
        if rest then out[#out + 1] = rest end
    end
    return out
end

-- ---------------------------------------------------------------- Class trips (ticket 19)
-- A class chain whose reward is an ability (ClassChains.lua: forms, spells, totems, pets, stances, poisons, class
-- mounts) is a reason to leave the ring at the next Hub, like a dungeon trip, once the character can pick up every step
-- (the chain's level). One trip runs the whole chain from first step to reward, across zones and continents, elites
-- included: the steps of the quest under way, or the chain's next pickup wherever its giver stands (the trainer's letter
-- first when the chain was never started), with the errands in each town it stops in. Class travel the character knows
-- (Teleport: Moonglade, a mage's teleports) is used when quicker. Ahead of dungeon trips, after the bag trip. A chain
-- quest abandoned drops that trip until Fresh Steps. Completionist the same. A Class trip's quests are on no Zone ring
-- (the ring builder leaves them out). Training stays a line: when the trip stops in the class
-- trainer's town with training due but too dear, "Plan: you need 2g 40s more to train at Grezz Ragefist; grind some
-- gold first."
local NONE = {}
local CLASS_TRAVEL = {    -- spell, where it lands (about)
    {spell = 18960, name = 'Teleport: Moonglade', mapID = 1450, x = 44.9, y = 45.1},
    {spell = 3567, name = 'Teleport: Orgrimmar', mapID = 1454, x = 48.0, y = 58.0},
    {spell = 3563, name = 'Teleport: Undercity', mapID = 1458, x = 84.0, y = 16.0},
    {spell = 3566, name = 'Teleport: Thunder Bluff', mapID = 1456, x = 22.0, y = 18.0},
    {spell = 3561, name = 'Teleport: Stormwind', mapID = 1453, x = 39.6, y = 79.6},
    {spell = 3562, name = 'Teleport: Ironforge', mapID = 1455, x = 25.5, y = 7.4},
    {spell = 3565, name = 'Teleport: Darnassus', mapID = 1457, x = 40.0, y = 82.0},
    -- A mage's Portals land where the Teleports do (zone-rings 29, Q4).
    {spell = 11417, name = 'Portal: Orgrimmar', mapID = 1454, x = 48.0, y = 58.0},
    {spell = 11418, name = 'Portal: Undercity', mapID = 1458, x = 84.0, y = 16.0},
    {spell = 11420, name = 'Portal: Thunder Bluff', mapID = 1456, x = 22.0, y = 18.0},
    {spell = 10059, name = 'Portal: Stormwind', mapID = 1453, x = 39.6, y = 79.6},
    {spell = 11416, name = 'Portal: Ironforge', mapID = 1455, x = 25.5, y = 7.4},
    {spell = 11419, name = 'Portal: Darnassus', mapID = 1457, x = 40.0, y = 82.0},
}
local CAST_SECONDS, QUICKER_SECONDS = 10, 30
R.CAST_SECONDS, R.QUICKER_SECONDS = CAST_SECONDS, QUICKER_SECONDS
local CAPITAL_NAME = {[1453] = 'Stormwind City', [1454] = 'Orgrimmar', [1455] = 'Ironforge', [1456] = 'Thunder Bluff',
    [1457] = 'Darnassus', [1458] = 'Undercity'}
-- The town a stop is in, for the trip's lines: a capital when the spot lies inside the city's own map (Turak Runetotem is
-- filed on Mulgore's map but stands in Thunder Bluff), else the zone.
-- The Capital (its map) a spot lies in, or nil.
function R.CapitalOf(loc)
    if type(loc) ~= 'table' or not loc.mapID then return nil end
    if CAPITAL_NAME[loc.mapID] then return loc.mapID end
    local i, a, b = E.World(loc.mapID, loc.x, loc.y)
    if not i then return nil end
    for m in pairs(CAPITAL_NAME) do
        local j, a1, b1 = E.World(m, 0, 0)
        local _, a2, b2 = E.World(m, 100, 100)
        if j == i and a1 and a2 and a >= math.min(a1, a2) and a <= math.max(a1, a2) and b >= math.min(b1, b2) and b <= math.max(b1, b2) then
            return m
        end
    end
end
local function townName(loc)
    local m = R.CapitalOf(loc)
    return m and CAPITAL_NAME[m] or P.ZoneName(loc)
end
local classIndex, classMemo = nil, {}
-- Every chain's quests (any faction): quest -> true. Profession trip chains too (crafting plan ticket 10).
function R.ClassQuest(q)
    local all = ns.ClassChains
    if type(q) == 'number' and ns.ProfessionTrips and ns.ProfessionTrips.Quest(q) then return true end
    if type(all) ~= 'table' or type(q) ~= 'number' then return false end
    if not (classIndex and classIndex.data == all) then
        classIndex = {data = all, quests = {}}
        for _, c in ipairs(all) do for _, id in ipairs(c.quests or NONE) do classIndex.quests[id] = true end end
    end
    return classIndex.quests[q] == true
end
-- The chains for this character's class, faction and race.
local function chainsFor(s)
    local all = ns.ClassChains
    if type(all) ~= 'table' or type(s) ~= 'table' then return NONE end
    local cls, race, faction = tostring(s.class or ''):upper(), tonumber(s.raceId), s.faction
    local k = cls .. ':' .. tostring(race) .. ':' .. tostring(faction)
    local m = classMemo[k]
    if m and m.data == all then return m.list end
    local list = {}
    for _, c in ipairs(all) do
        if c.class == cls and c.faction == faction then
            local ok = race == nil
            for _, r in ipairs(c.races or NONE) do if r == race then ok = true end end
            if ok then list[#list + 1] = c end
        end
    end
    classMemo[k] = {data = all, list = list}
    return list
end
local function live(s, q) local l = s.quests and s.quests[q] return type(l) == 'table' and l or nil end
local function inLog(s, q) local l = live(s, q) return l ~= nil and (l.inLog == true or l.inLog == 1) end
local function finished(s, q)
    local l = live(s, q)
    return (s.completed and s.completed[q]) == true or l ~= nil and (l.rewarded == true or l.rewarded == 1)
end
local function spellKnown(id) return E.Call(IsPlayerSpell, id) == true or E.Call(IsSpellKnown, id) == true end
-- Done: every final quest handed in, or every ability it teaches known.
local function chainDone(c, s)
    local all = true
    for _, f in ipairs(c.finals or NONE) do if not finished(s, f) then all = false break end end
    if all then return true end
    if not (c.spells and c.spells[1]) then return false end
    for _, id in ipairs(c.spells) do if not spellKnown(id) then return false end end
    return true
end
-- Abandoned: a chain quest seen in the log is gone without being handed in. Kept until Fresh Steps.
R.classSeen = {}
local function dropped(c, s)
    local list = E.db and type(E.db.classTripDropped) == 'table' and E.db.classTripDropped
    if list and list[c.key] then return true end
    for _, q in ipairs(c.quests) do
        if inLog(s, q) then R.classSeen[q] = true
        elseif R.classSeen[q] then
            R.classSeen[q] = nil
            -- Just handed in, the game may say so before the character's state does.
            local now = E.QuestState and E.QuestState(q)
            if not finished(s, q) and not (type(now) == 'table' and now.rewarded == true) and E.db then
                E.db.classTripDropped = list or {}
                E.db.classTripDropped[c.key] = true
                return true
            end
        end
    end
    return false
end
local function eligible(q, s)
    local planner = ns.ForeverQuestPlanner
    if planner and planner.Eligible then
        local ok, yes = pcall(planner.Eligible, q, s)
        return ok and yes == true
    end
    local data = ns.ForeverQuestData
    local f = data and data.quests and data.quests[q]
    return f ~= nil and (tonumber(f.min_level) or 0) <= (tonumber(s.level) or 0)
end
local function startOf(q) return P.QuestStartPoint and P.QuestStartPoint(q) end
-- The quest under way (in the log), else the next pickup: the earliest step not yet done that the character can take,
-- the nearest giver among alternatives (a letter from several trainers).
local function nextStep(c, s)
    local doneStep, busy = 0, nil
    for i, q in ipairs(c.quests) do
        if finished(s, q) then doneStep = math.max(doneStep, c.steps[i] or 0)
        elseif inLog(s, q) and not busy then busy = q end
    end
    if busy then return busy, false, doneStep > 0 end
    local best, bestStep, bestD
    for i, q in ipairs(c.quests) do
        local step = c.steps[i] or i
        if step > doneStep and (not bestStep or step <= bestStep) and not finished(s, q) and eligible(q, s) then
            local at = startOf(q)
            local d = at and type(s.position) == 'table' and (yards(s.position, at) or P.TravelSeconds(s.position, at, 7, s.faction))
            if not bestStep or step < bestStep or d and (not bestD or d < bestD) then best, bestStep, bestD = q, step, d or huge end
        end
    end
    return best, best ~= nil, doneStep > 0, bestD
end
-- The due Class trips: {chain, quest (the one under way or to pick up), pickup (true: not in the log yet)}. One per
-- ability: of a chain's versions (a priest's letter from each city) the one begun, else the nearest.
function R.ClassDue(s)
    local out, level = {}, type(s) == 'table' and tonumber(s.level)
    if not level then return out end
    local groups, order, doneGroup = {}, {}, {}
    local list = chainsFor(s)
    -- Profession trips' chains (crafting plan ticket 10): quest ranks and a picked specialization.
    local PT = ns.ProfessionTrips
    if PT then
        local mine = PT.ChainsFor(s)
        if mine[1] then
            local both = {}
            for _, c in ipairs(list) do both[#both + 1] = c end
            for _, c in ipairs(mine) do both[#both + 1] = c end
            list = both
        end
    end
    for _, c in ipairs(list) do
        local g = c.group or (c.class .. ':' .. tostring(c.ability) .. ':' .. c.level)
        if chainDone(c, s) then doneGroup[g] = true end
    end
    for _, c in ipairs(list) do
        local g = c.group or (c.class .. ':' .. tostring(c.ability) .. ':' .. c.level)
        if level >= c.level and not doneGroup[g] and not dropped(c, s) then
            local q, pickup, begun, d = nextStep(c, s)
            if q then
                local cand, have = {chain = c, quest = q, pickup = pickup, begun = begun or not pickup, d = d or huge}, groups[g]
                if not have then groups[g], order[#order + 1] = cand, g
                elseif cand.begun and not have.begun or cand.begun == have.begun and cand.d < have.d then groups[g] = cand end
            end
        end
    end
    for _, g in ipairs(order) do out[#out + 1] = groups[g] end
    return out
end
-- The chain a quest belongs to when its Class trip is due (Stage 1 never drops its steps as gray or risky).
function R.ClassChainOf(q, s)
    if not R.ClassQuest(q) then return nil end
    for _, d in ipairs(R.ClassDue(s)) do
        for _, id in ipairs(d.chain.quests) do if id == q then return d.chain end end
    end
end
-- QuestPlan's P.Apply, before planning: each due chain's next pickup becomes a step wherever its giver stands (GF lists
-- far pickups only for a chain like this), and the chain's steps are marked (row._classChain).
function R.ClassPickups(out, s)
    local due = R.ClassDue(s)
    if not due[1] then return end
    local mine, have = {}, {}
    for _, d in ipairs(due) do for _, q in ipairs(d.chain.quests) do mine[q] = d.chain.key end end
    for _, row in ipairs(out) do
        if type(row) == 'table' and type(row.quest) == 'number' then
            if row.id then have[row.id] = true end
            if mine[row.quest] then row._classChain = mine[row.quest] end
        end
    end
    local data = ns.ForeverQuestData
    for _, d in ipairs(due) do
        local q = d.pickup and d.quest
        local at = q and startOf(q)
        if at and not have['fq:' .. q .. ':accept:0'] then
            local f = data and data.quests and data.quests[q]
            local title = 'Accept ' .. (f and f.title or ('quest ' .. q))
            table.insert(out, 1, {id = 'fq:' .. q .. ':accept:0', quest = q, kind = 'accept', title = title, body = title,
                category = 'Questing', destination = at, zone = at.zone, level = f and f.level, questStep = true,
                source = 'Bundled quest facts', classPickup = true, _classChain = d.chain.key})
            have['fq:' .. q .. ':accept:0'] = true   -- a first step two chains share (Devourer of Souls) is one step
        end
    end
end
-- Refit (R.Place): a step of a Class trip's chain new to the plan (the next pickup, a hand-in now ready) joins that trip.
function R.PlaceClass(blocks, st)
    local key = st.row and st.row._classChain
    if not key then return false end
    for _, b in ipairs(blocks) do
        if b.classTrip == key then
            b.route[#b.route + 1], b.stops[#b.stops + 1] = st, st
            if b.quests then b.quests[st.row.quest] = true end
            b.minutes = (b.minutes or 0) + (st.work or 0) / 60
            return true
        end
    end
    return false
end
-- "Plan: you need 2g 40s more to train at Grezz Ragefist; grind some gold first." when the trip stops in the class
-- trainer's town, training is due and the money covers none of it (else the training line, or nothing).
local function goldLine(s, spots)
    local D = ns.PlanData
    local list = D and D.classTrainers and D.classTrainers[tostring(s.class or ''):upper()]
    local training = list and P.Training and P.Training(s)
    if not (training and #(training.list or NONE) > 0) or not P.CanAffordTraining or P.CanAffordTraining(s, training) then return nil end
    local money = tonumber(s.money) or tonumber(E.Call(GetMoney)) or 0
    local need = (tonumber(training.cost) or 0) - money
    if need <= 0 then return nil end
    for _, t in ipairs(list) do
        if (not t.faction or t.faction == s.faction) and inTownOf(t, spots) then
            local V = ns.QuestValue
            return format('Plan: you need %s more to train at %s; grind some gold first.', V and V.Money and V.Money(need) or (need .. 'c'), t.name)
        end
    end
end
-- The class travel spells this character knows (a mage's Teleports and Portals, a druid's Teleport: Moonglade).
function R.ClassTravel()
    local out = {}
    for _, t in ipairs(CLASS_TRAVEL) do if spellKnown(t.spell) then out[#out + 1] = t end end
    return out
end
-- Class travel the character knows, when it reaches the trip's first stop quicker than the usual way.
local function travelLine(s, to)
    if type(to) ~= 'table' or type(s.position) ~= 'table' then return nil end
    local speed = P.RunSpeed and P.RunSpeed(s) or 7
    local usual
    for _, t in ipairs(CLASS_TRAVEL) do
        if t.mapID == to.mapID and s.position.mapID ~= to.mapID and spellKnown(t.spell) then
            usual = usual or P.TravelSeconds(s.position, to, speed, s.faction) or huge
            local via = CAST_SECONDS + (P.TravelSeconds(spot(t.mapID, t.x, t.y), to, speed, s.faction) or 0)
            if via < usual - QUICKER_SECONDS then
                return format('Use %s to get to %s: it\'s quicker.', t.name, townName(to))
            end
        end
    end
end
-- R.Critical, first: the due Class trips' steps (taken from every trip, the ring under way included) become one trip
-- per chain, with the errands in their towns (as dungeon trips take them; the ring under way keeps its own steps).
local function classTrips(blocks, s, make, add, current)
    local due = R.ClassDue(s)
    if not due[1] then return blocks end
    local byQuest, trips, tripOf = {}, {}, {}
    for _, d in ipairs(due) do for _, q in ipairs(d.chain.quests) do byQuest[q] = d end end
    for _, b in ipairs(blocks) do
        if not b.bagRun then
            for _, st in ipairs(b.stops) do
                local d = type(st.loc) == 'table' and byQuest[st.row.quest]
                if d then
                    local t = tripOf[d]
                    if not t then
                        t = {spots = {}, due = {}, d = d}
                        tripOf[d], trips[#trips + 1] = t, t
                    end
                    t.spots[#t.spots + 1], t.due[st] = st.loc, true
                    if st.row.quest == d.quest and (not t.lead or (KIND_ORDER[st.row.kind] or 4) < (KIND_ORDER[t.lead.row.kind] or 4)) then t.lead = st end
                end
            end
        end
    end
    if not trips[1] then return blocks end
    -- A Profession trip whose first stop is in a Class trip's town goes with it, as one trip (crafting plan ticket 10).
    local kept = {}
    for _, t in ipairs(trips) do
        local into
        if t.d.chain.profession then
            local loc = t.lead and t.lead.loc or t.spots[1]
            for _, o in ipairs(trips) do
                if not into and o ~= t and not o.d.chain.profession and inTownOf(loc, o.spots) then into = o end
            end
        end
        if into then
            for st in pairs(t.due) do into.due[st] = true end
            for _, sp in ipairs(t.spots) do into.spots[#into.spots + 1] = sp end
            into.with = into.with or {}
            into.with[#into.with + 1] = t
        else
            kept[#kept + 1] = t
        end
    end
    trips = kept
    for _, t in ipairs(trips) do
        local loc = t.lead and t.lead.loc or t.spots[1]
        t.zone = townName(loc)
        t.block = make(loc.mapID, format(t.d.chain.profession and 'Profession trip (%s)' or 'Class trip (%s)', t.zone))
    end
    local function tripFor(st, from)
        for _, t in ipairs(trips) do if t.due[st] then return t end end
        if from == current or from.ring or from.critical then if from == current or st.row.kind == 'objective' then return nil end end
        for _, t in ipairs(trips) do if inTownOf(st.loc, t.spots) then return t end end
    end
    local out = carve(blocks, function(b) return b.bagRun end, tripFor, make, add)
    local level, data = tonumber(s.level) or 0, ns.ForeverQuestData
    for _, t in ipairs(trips) do
        local b, c = t.block, t.d.chain
        local f = data and data.quests and data.quests[t.d.quest]
        b.critical, b.classTrip, b.siblingOf = true, c.key, {}
        local PT = ns.ProfessionTrips
        if c.profession and PT then
            b.professionTrip = c.profession
            b.criticalLine = PT.ChainLine(c, s, f and f.title or ('quest ' .. t.d.quest), t.zone)
        else
            b.criticalLine = format('Plan: you\'re level %d, so GF goes for %s now (%s), with the other errands in %s.', level, tostring(c.ability),
                f and f.title or ('quest ' .. t.d.quest), t.zone)
        end
        -- The Profession trips merged into this Class trip: their lines too (crafting plan ticket 10).
        for _, w in ipairs(t.with or NONE) do
            local wf = data and data.quests and data.quests[w.d.quest]
            b.alsoLines = b.alsoLines or {}
            b.alsoLines[#b.alsoLines + 1] = PT and PT.ChainLine(w.d.chain, s, wf and wf.title or ('quest ' .. w.d.quest), t.zone) or nil
        end
        b.trainLine = goldLine(s, t.spots)
        b.professionLine = professionLine(t.spots, t.zone)
        b.legLine = travelLine(s, t.lead and t.lead.loc or t.spots[1])
        out[#out + 1] = b
    end
    return out
end

function R.Critical(blocks, s, make, add, homeMap)
    R.held = nil
    -- Back from a Holiday (holiday rings ticket 06): the Return Hub first; a trip due meanwhile leaves from there.
    if R.from and R.from.returning then
        R.held = true
        return blocks
    end
    local current
    for _, b in ipairs(blocks) do if b.ring and b.mapID == homeMap then current = b end end
    if current and R.from and R.from.map == homeMap then
        R.held = true
        return blocks
    end
    -- Class trips (ticket 19), Completionist too. A due dungeon never makes a trip (zone-rings 31, ADR 0008): its
    -- quests wait for the Dungeon run the player starts with Prepare Quests.
    return classTrips(blocks, s, make, add, current)
end
-- QuestPlan's P.Build, after R.Critical: a trip made only of Critical quests' pickups and objectives is no trip (zone-rings
-- 31: "GF never makes a trip for one Critical quest"). Those steps go under Later (`tail`); its hand-ins stay, a hand-in
-- Trip. The ring under way (`homeMap`'s), the bag trip and Class trips keep theirs. Returns the blocks left.
local function criticalStep(st, s)
    return type(st.row.quest) == 'number' and P.Critical(st.row.quest, s) ~= nil
end
function R.NoCriticalTrips(blocks, s, tail, homeMap, make, add)
    local out = {}
    for _, b in ipairs(blocks) do
        local only, some = not (b.bagRun or b.classTrip or b.holiday or (b.ring and b.mapID == homeMap)), false
        for _, st in ipairs(only and b.stops or NONE) do
            if not criticalStep(st, s) then only = false break end
            if st.row.kind ~= 'turnin' then some = true end
        end
        if only and some then
            local rest
            for _, st in ipairs(b.stops) do
                if st.row.kind ~= 'turnin' then
                    tail[#tail + 1] = st
                else
                    if not rest then
                        rest = make(b.mapID, b.zone)
                        for k, v in pairs(b) do if not TRIP_KEYS[k] then rest[k] = v end end
                    end
                    if not add(rest, st) then tail[#tail + 1] = st end
                end
            end
            if rest and rest.stops[1] then out[#out + 1] = rest end
        else
            out[#out + 1] = b
        end
    end
    return out
end
-- A trip of nothing but hand-ins on another ring: a hand-in Trip (ADR 0006), offered between Petals.
local function handInOnly(b)
    if b.bagRun or not b.stops[1] then return false end
    for _, st in ipairs(b.stops) do if st.row.kind ~= 'turnin' then return false end end
    return true
end
-- QuestPlan's P.Build: every trip in one fixed order (live-audit 06; zone-rings spec "Class trips", ADR 0006), never by
-- score. By kind: the Class trips (ticket 19) as they came due, the Profession trips (crafting plan ticket 10), the trip
-- that leads (`lead`: the ring under way or the Band's pick), the hand-in Trips, then every other trip in the Band's
-- order seen from the lead's zone. No dungeon trips (zone-rings 31: a Dungeon run leads only once the player starts it).
-- The bag trip and a Holiday go in front afterwards (P.Build). The order changes only when the trips do (one done,
-- abandoned or come due, a level-up turning quests gray), never from values changing or from walking.
function R.TripOrder(blocks, s, lead, speed, faction)
    local class, prof, handIns, rest = {}, {}, {}, {}
    -- Seen from the middle of the lead's zone, else of the zone the player is in: never their exact spot.
    local zone = lead and lead.mapID or type(s.position) == 'table' and s.position.mapID
    local from = zone and {mapID = zone, x = 50, y = 50} or nil
    -- A Class or Profession trip picked to lead keeps its kind's place.
    if lead and (lead.classTrip or lead.professionTrip) then lead = nil end
    for _, b in ipairs(blocks) do
        b.handIn = nil
        if b == lead then
        elseif b.professionTrip then prof[#prof + 1] = b
        elseif b.classTrip then class[#class + 1] = b
        elseif handInOnly(b) then b.handIn, handIns[#handIns + 1] = true, b
        else rest[#rest + 1] = b end
    end
    bandFrom(handIns, s, from, speed, faction)
    bandFrom(rest, s, from, speed, faction)
    local n = 0
    for _, list in ipairs({class, prof, {lead}, handIns, rest}) do
        for _, b in ipairs(list) do n = n + 1 blocks[n] = b end
    end
end
-- Ready hand-ins that go before the ring under way (live-audit 33 and 37, owner 2026-12-15), as one short trip, then back
-- to the ring. Three rules:
--   * "33 B", with no Petal locked: every ready hand-in in the zone the player stands in, when that zone isn't the
--     ring's own (its zone, or a Capital it carries).
--   * "B with a one minute limit": a ready hand-in within about a minute's travel, in any zone, locked into a Petal
--     (zone-rings 26) or not. The lock stays. On the ring's own zone with no Petal locked, only one at a Hub: the ring
--     orders the lone givers out on its Petals.
--   * At a Hub of the ring (37), one such hand-in brings the Hub's other ready hand-ins and then the quests it offers up
--     to HERE_LEVELS above the player. With the last hand-in done they stay while the player is in town: walking off
--     leaves them to the ring. Another ring's pickups wait for that ring.
-- When the list already starts with a Petal that starts with every one of those hand-ins, they stay in it.
-- About a minute: Sen'jin Village is 65 s from the Echo Isles' eggs, the owner's own example (live-audit 34). The rest
-- of the Hub may be a little farther (HUB_SECONDS). What is already in the trip stays HERE_EDGE longer, so the list
-- doesn't flip back and forth at the edge.
local HERE_SECONDS, HUB_SECONDS, HERE_EDGE, HERE_LEVELS = 75, 100, 25, 1
local function onRing(loc, map) return loc.mapID == map or R.HostMap(loc.mapID) == map end
-- A hand-in or pickup these rules may move at all.
local function movable(row)
    local loc = row.destination
    return (row.kind == 'turnin' or row.kind == 'accept') and type(row.quest) == 'number' and type(loc) == 'table' and loc.mapID
        and not (row._holiday or row.pickOne or row._questRisk or R.ClassQuest(row.quest)) and true or false
end
-- The Hub (its index) of `map`'s ring a step is done at, or nil: another ring's, or a lone giver out on a Petal.
local function hubOf(row, map, list, ring)
    local place = onRing(row.destination, map) and placeOf(row, row.destination, list, ring)
    return place and not place.stop and place.hub or nil
end
local function atLevel(q, s)
    local facts = questFacts(q)
    local level = facts and tonumber(facts.level)
    return level ~= nil and level <= (tonumber(s.level) or 1) + HERE_LEVELS
end
-- The quests the Petal under way starts by handing in.
local function leadingHandIns(route)
    local leading = {}
    for _, st in ipairs(route or NONE) do
        if st.row.kind ~= 'turnin' then break end
        leading[st.row.quest] = true
    end
    return leading
end
-- Seconds to a spot, or nil when it is out of these rules' reach (most steps: no travel sums for them).
local function reach(s, loc, speed)
    local d = yards(s.position, loc)
    if not d or d / speed > HUB_SECONDS + HERE_EDGE then return nil end
    return P.TravelSeconds(s.position, loc, speed, s.faction)
end
-- The ready hand-ins that go first by themselves: hubOfStep[row] = the Hub on the ring under way, or false; and whether
-- any of them isn't at the start of the Petal (`leading`) already. `at(row)` gives a step's Hub, or nil.
local function dueHandIns(rows, s, map, speed, leading, inTrip, at)
    local lock = currentLock()
    local locked = lock and not lock.done
    local hubOfStep, lifted = {}, false
    for _, row in ipairs(rows) do
        if row.kind == 'turnin' and movable(row) then
            local loc = row.destination
            local own = onRing(loc, map)
            local goes = not locked and not own and loc.mapID == s.position.mapID
            local seconds = not goes and reach(s, loc, speed)
            goes = goes or seconds and seconds <= HERE_SECONDS + (inTrip[row.quest] and HERE_EDGE or 0)
            local hub = goes and own and at(row) or false
            if goes and (locked or not own or hub) then
                hubOfStep[row] = hub
                lifted = lifted or not leading[row.quest]
            end
        end
    end
    return hubOfStep, lifted
end
-- Adds what those hand-ins bring along: the rest of their Hubs' hand-ins, and the pickups there. `open`: the Hubs with a
-- hand-in due; `left`: the Hubs of the trip under way, whose pickups stay while the player is in town.
local function addHubSteps(hubOfStep, rows, s, map, speed, open, left, inTrip, at)
    local capital = R.HostMap(s.position.mapID) == map and s.position.mapID ~= map and s.position.mapID
    for _, row in ipairs(rows) do
        local loc = row.destination
        if hubOfStep[row] == nil and movable(row) and onRing(loc, map) and (row.kind == 'turnin' or atLevel(row.quest, s)) then
            local seconds = reach(s, loc, speed)
            if seconds and seconds <= HUB_SECONDS + (inTrip[row.quest] and HERE_EDGE or 0) then
                local hub = at(row)
                local inTown = capital == loc.mapID or yards(s.position, loc) <= TOWN_YARDS
                if hub and (open[hub] or left[hub] and inTown) then hubOfStep[row] = hub end
            end
        end
    end
end
-- The steps that go first right now: hubOfStep (as above), empty when none does. `map` is the zone of the ring under
-- way, `route` the steps of its Petal when the list starts with it.
local function goFirst(rows, s, map, speed, route)
    local old = P.locked and P.locked.plan and P.locked.plan.blocks[1]
    old = old and old.hereHandIns and old or nil
    local inTrip, left = old and old.quests or NONE, old and old.hereHubs or NONE
    local ring, list = (rings() or NONE)[map], nil
    local function at(row)
        if not ring then return nil end
        list = list or places(map, ring)
        return hubOf(row, map, list, ring)
    end
    local hubOfStep, lifted = dueHandIns(rows, s, map, speed, leadingHandIns(route), inTrip, at)
    if not lifted and not next(left) then return {} end
    local open = {}
    for _, hub in pairs(hubOfStep) do if hub then open[hub] = true end end
    if next(open) or next(left) then addHubSteps(hubOfStep, rows, s, map, speed, open, left, inTrip, at) end
    return hubOfStep
end
-- What goes first right now, as one string, kept with the order held (QuestPlan's P.locked.here): when it changes, the
-- order is planned afresh (S2.decision), so the trip shows on arriving and goes when done or left behind. A bag trip or
-- a Holiday in front goes on undisturbed.
function R.HereKey(plan, rows, s, speed)
    local lead = R.UnderWay(plan)
    if not (lead and plan.leadMap and type(s.position) == 'table') or lead.bagRun or lead.holiday then return '' end
    local list = {}
    for row in pairs(goFirst(rows, s, plan.leadMap, speed, lead.ringHub and lead.route or nil)) do list[#list + 1] = row end
    return key(list)
end
-- The trip's name: its Hub on the ring under way, else its zone, else just nearby.
local function hereName(trip, ring)
    local hub, map = next(trip.hereHubs), trip.stops[1].loc.mapID
    local kind = 'Pickups'
    for _, st in ipairs(trip.stops) do
        if st.row.kind == 'turnin' then kind = 'Hand-ins' end
        if trip.hubOfStep[st.row] ~= hub then hub = nil end
        if st.loc.mapID ~= map then map = nil end
    end
    if hub then return format('%s in %s', kind, ring.hubs[hub].name) end
    return map and format('%s in %s', kind, P.ZoneName({mapID = map})) or kind .. ' nearby'
end
-- The trip (nil when nothing goes first) and the trips left. Its stops come out of the others, never the bag trip, a
-- Holiday, a Class or Profession trip. It has no map of its own, as the bag trip, so the trip under way and the saved
-- ring place stay the ring's. `make`/`add` are QuestPlan's newBlock/addStop.
function R.HereHandIns(blocks, rows, s, lead, speed, make, add)
    if not (lead and lead.mapID and type(s.position) == 'table') then return nil, blocks end
    local petal = blocks[1] == lead and lead.ringParts and lead.ringParts[1]
    local hubOfStep = goFirst(rows, s, lead.mapID, speed, petal and petal.route or nil)
    if next(hubOfStep) == nil then return nil, blocks end
    local trip = make(nil, '')
    local into = {block = trip}
    blocks = carve(blocks, function(b) return b.bagRun or b.holiday or b.classTrip or b.professionTrip end,
        function(st) return hubOfStep[st.row] ~= nil and into or nil end, make, add)
    if not trip.stops[1] then return nil, blocks end
    trip.hereHandIns, trip.hubOfStep, trip.hereHubs = true, hubOfStep, {}
    for _, st in ipairs(trip.stops) do
        local hub = hubOfStep[st.row]
        if hub then trip.hereHubs[hub] = true end
    end
    trip.zone = hereName(trip, rings()[lead.mapID])
    return trip, blocks
end
-- The trip's walk, once routed: at each Hub the hand-ins come before the pickups.
function R.HandInsFirst(trip)
    local route, waiting, left = {}, {}, {}
    local function hub(st) return trip.hubOfStep[st.row] or 0 end
    for _, st in ipairs(trip.route) do if st.row.kind == 'turnin' then left[hub(st)] = (left[hub(st)] or 0) + 1 end end
    for _, st in ipairs(trip.route) do
        local h = hub(st)
        if st.row.kind == 'turnin' then
            route[#route + 1], left[h] = st, left[h] - 1
            if left[h] == 0 then
                for _, pickup in ipairs(waiting[h] or NONE) do route[#route + 1] = pickup end
                waiting[h] = nil
            end
        elseif (left[h] or 0) > 0 then
            waiting[h] = waiting[h] or {}
            table.insert(waiting[h], st)
        else
            route[#route + 1] = st
        end
    end
    trip.route, trip.last = route, route[#route].loc
end
-- R.Decide, standing in a Hub of the ring under way: a Class trip came due since the order was planned (a level-up out
-- on a Petal, a plan made mid-ring), so the Hub plans afresh; Completionist too (ticket 19). `known` = the Class trips
-- due when it was planned at a Hub. A due dungeon never leaves the ring (zone-rings 31).
function R.DueElsewhere(lock, rows, s, known)
    for _, d in ipairs(R.ClassDue(s)) do if not (known and known['class:' .. d.chain.key]) then return true end end
    return false
end
-- R.Lock: the Class trips a plan made at a Hub already weighed (none when the plan was made mid-ring).
function R.DueSet(rows, s)
    local due = {}
    if R.held then return due end
    for _, d in ipairs(R.ClassDue(s)) do due['class:' .. d.chain.key] = true end
    return due
end

-- ---------------------------------------------------------------- dungeon steps, inside and ahead (ticket 16)
-- A quest step picked up or handed in inside a dungeon or raid, and a dungeon quest's objective there, belongs to that
-- dungeon's trip, never a ring. Outside it waits for the run (QuestPlan's S1.awaits): one line under Later,
-- and the dungeon trip's first stop lists it ahead of time. Inside, the dungeon's steps go first (hand-ins, pickups,
-- then objectives), each with its How line; a quest started by an item that drops there is picked up first. Questing
-- inside never lets go of the order under way (R.Within). The outside steps of a dungeon's series stay where they are.
local NEAR_ENTRANCE, EMPTY = 300, {}
local function nameKey(name)
    if type(name) ~= 'string' then return nil end
    return (name:lower():gsub('^the ', ''):gsub('[^%w]', ''))
end
R.NameKey = nameKey
local function asSpot(e)
    if type(e) ~= 'table' then return nil end
    if e.mapID then return e end
    if type(e[1]) == 'number' then return spot(e[1], e[2], e[3], e[4]) end
end
-- Each dungeon's own map (where its quests are filed): the map most of its quests name that is not a zone of the world
-- (zones and capitals are maps 1400-1499).
local mapMemo
function R.DungeonMaps()
    local all, n = P.DungeonFacts(), 0
    for _ in pairs(all) do n = n + 1 end
    if mapMemo and mapMemo.n == n then return mapMemo end
    local byMap = {}
    for name, d in pairs(all) do
        local count, best = {}, nil
        for _, ref in ipairs(type(d.quests) == 'table' and d.quests or EMPTY) do
            local f = questFacts(type(ref) == 'table' and tonumber(ref.id) or tonumber(ref))
            local m = f and tonumber(f.zoneMapID)
            if m and not (m >= 1400 and m < 1500) then
                count[m] = (count[m] or 0) + 1
                if not best or count[m] > count[best] then best = m end
            end
        end
        if best and not byMap[best] then byMap[best] = name end
    end
    mapMemo = {n = n, byMap = byMap}
    return mapMemo
end
-- Whether GF places someone (a quest's starts or ends) anywhere out in the world.
local function placedOutside(list, points)
    if type(points) == 'table' and points[1] then return true end
    local data = ns.ForeverQuestData
    local spawns = data and data.spawns or EMPTY
    for _, w in ipairs(list or EMPTY) do
        local l = spawns[tostring(w.kind) .. ':' .. tostring(w.id)]
        if type(l) == 'table' and l[1] then return true end
    end
    return false
end
local function startsWithItem(f)
    for _, st in ipairs(f and f.starts or EMPTY) do if st.kind == 'item' then return true end end
    return false
end
-- The dungeons a chain's dungeon work is joined to (ns.DungeonRunQuests, zone-rings 30), by name, with inside = true
-- when it is picked up in there; nil for any other quest.
local joinedMemo
function R.JoinedDungeons(q)
    if not joinedMemo then
        joinedMemo = {}
        for _, f in ipairs(ns.DungeonRunQuests or EMPTY) do
            local list = joinedMemo[f.quest] or {}
            list[#list + 1] = f.dungeon
            list.inside = list.inside or f.inside
            joinedMemo[f.quest] = list
        end
    end
    return joinedMemo[q]
end
-- The dungeon a step happens inside, or nil. `inside` (the player is in a dungeon): a pickup from an item in the bags
-- counts too when the quest is that dungeon's (its item drops there). `all`: P.DungeonFacts(), when the caller has it.
function R.StepDungeon(row, inside, all)
    local q = type(row) == 'table' and tonumber(row.quest)
    if not q then return nil end
    local f = questFacts(q)
    all = all or P.DungeonFacts()
    local h = P.HANDIN and P.HANDIN[q]
    if row.kind == 'turnin' and h and h.inside and all[h.inside] then return all[h.inside] end
    local chain = P.DungeonChains()[q]
    local own = f and R.DungeonMaps().byMap[tonumber(f.zoneMapID)]
    local d = own and all[own] or chain and chain.final and chain.dungeon and all[chain.dungeon.name]
    -- Dungeon work joined to more than one dungeon (Final Preparations' bracers in both halves of Blackrock Spire,
    -- zone-rings 30): inside, the one the player is in.
    local joined = R.JoinedDungeons(q)
    if inside and joined and #joined > 1 then
        local here = R.Inside(E.state) or EMPTY
        for _, name in ipairs(joined) do if here[name] and all[name] then d = all[name] end end
    end
    if not d then return nil end
    local ev = ns.QuestLocationEvidence and ns.QuestLocationEvidence[q]
    if row.kind == 'turnin' then
        return own and f.ends and f.ends[1] and not placedOutside(f.ends, ev and ev.endPoints) and d or nil
    elseif row.kind == 'accept' then
        if row.questStarterItem or startsWithItem(f) then return inside and d or nil end
        if joined and joined.inside then return d end   -- picked up inside (Return to Bodley, zone-rings 30)
        return own and f.starts and f.starts[1] and not placedOutside(f.starts, ev and ev.startPoints) and d or nil
    elseif row.kind == 'objective' then
        -- Objectives GF places out in the world, away from the entrance, stay steps.
        local dest, entrance = row.destination, asSpot(d.entrance)
        if type(dest) ~= 'table' or dest.mapID == tonumber(f and f.zoneMapID) and own then return d end
        local i, x, y = E.World(dest.mapID, dest.x, dest.y)
        local j, u, v
        if entrance then j, u, v = E.World(entrance.mapID, entrance.x, entrance.y) end
        if i and j and (i ~= j or math.sqrt((u - x) ^ 2 + (v - y) ^ 2) > NEAR_ENTRANCE) then return nil end
        return d
    end
end
-- The ring the player is questing now: the Petal lock's while it is under way, else the ring of the zone they stand in.
function R.RingNow(s)
    local lock = currentLock()
    if lock and not lock.done then return lock.map end
    local pos = type(s) == 'table' and s.position
    return type(pos) == 'table' and R.HostMap(pos.mapID) or nil
end
-- The dungeon whose Dungeon run the player started and is preparing (Prepare Quests, not paused), by name key; or nil.
local function preparing()
    local g = E.db and E.db.dungeonPrepGoal
    return type(g) == 'table' and not g.paused and nameKey(g.name) or nil
end
R.Preparing = preparing
-- The dungeon a step waits for when it is a step of that dungeon's quest series done outdoors in the zone of its
-- entrance, off the ring under way (zone-rings 31, Q1 and Q2: Ambassador Malcin's head for An Unholy Alliance, outside
-- Razorfen Downs in The Barrens); nil otherwise. Pickups and objectives only (hand-ins go on a Capital visit or hand-in
-- Trip). On the ring under way it is ring work (Q8); in another zone, ordinary work. A run under way takes it along.
function R.WaitsNearEntrance(row, s)
    if type(row) ~= 'table' or (row.kind ~= 'accept' and row.kind ~= 'objective') or type(row.quest) ~= 'number' then return nil end
    local dest = row.destination
    if type(dest) ~= 'table' or not dest.mapID or not P.Critical(row.quest, s) then return nil end
    local c = P.DungeonChains()[row.quest]
    local d = c and c.dungeon and (P.DungeonFacts()[c.dungeon.name] or c.dungeon)
    local entrance = d and asSpot(d.entrance)
    if not (entrance and dest.mapID == entrance.mapID) or R.HostMap(dest.mapID) == R.RingNow(s) then return nil end
    if preparing() == nameKey(d.name) then return nil end
    return d
end
-- The dungeons the player is in (a dungeon with wings matches each wing), as a set of names, or nil.
function R.Inside(s)
    local inside, kind = E.Call(IsInInstance)
    if inside ~= true or kind and kind ~= 'party' and kind ~= 'raid' then return nil end
    local here, k = {}, nameKey((E.Call(GetInstanceInfo)))
    if k and k ~= '' then
        for name in pairs(P.DungeonFacts()) do
            local nk = nameKey(name)
            if nk == k or nk:sub(1, #k) == k then here[name] = true end
        end
    end
    if not next(here) then
        local m = type(s) == 'table' and type(s.position) == 'table' and tonumber(s.position.mapID)
        local name = m and R.DungeonMaps().byMap[m]
        if not name then return nil end
        here[name] = true
    end
    return here
end
-- The quests each dungeon gives out inside (a giver GF places nowhere out in the world, like Maur Grimtotem's corpse
-- in Ragefire Chasm), by dungeon name. Item starts are left out: their pickups come from the bags.
local pickupMemo
function R.InsidePickups()
    if pickupMemo then return pickupMemo end
    local data = ns.ForeverQuestData
    local byName = {}
    -- Once a session, over every quest: the dungeon facts are built once, and a plan built in slices may stop between
    -- quests (live-audit 30: about a second in one frame before).
    local all, pause = P.DungeonFacts(), E.PlanPause
    for q, f in pairs(data and data.quests or EMPTY) do
        if pause then pause() end
        if type(q) == 'number' and type(f) == 'table' and not f.repeatable and not startsWithItem(f) then
            local d = R.StepDungeon({quest = q, kind = 'accept'}, nil, all)
            if d then
                byName[d.name] = byName[d.name] or {}
                table.insert(byName[d.name], q)
            end
        end
    end
    for _, list in pairs(byName) do sort(list) end
    pickupMemo = byName
    return byName
end
-- Never planned: the real-money quests and holiday quests.
local NEVER = {[60860] = true, [60870] = true}
-- Pickup steps inside the dungeons in `here` for quests the character can take now and has no step for yet.
local function insidePickups(out, s, here)
    local planner, data = ns.ForeverQuestPlanner, ns.ForeverQuestData
    if not (planner and planner.Eligible) then return {} end
    local have, rows = {}, {}
    for _, row in ipairs(out) do if type(row) == 'table' and row.quest then have[row.quest] = true end end
    local names = data and data.names or EMPTY
    for name in pairs(here) do
        for _, q in ipairs(R.InsidePickups()[name] or EMPTY) do
            local f, live = questFacts(q), s.quests and s.quests[q]
            local seasonal = planner.seasonalQuests and planner.seasonalQuests[q]
            if not have[q] and not NEVER[q] and not seasonal and not (live and live.inLog) then
                local ok, eligible = pcall(planner.Eligible, q, s)
                if ok and eligible then
                    local st = f.starts[1]
                    local giver = names[tostring(st.kind) .. ':' .. tostring(st.id)]
                    local title = 'Accept ' .. (f.title or ('quest ' .. q))
                    rows[#rows + 1] = {id = 'fq:' .. q .. ':accept:0', quest = q, kind = 'accept', slot = nil, title = title,
                        body = type(giver) == 'string' and format('%s from %s, inside %s.', title, giver, name) or format('%s inside %s.', title, name),
                        category = 'Questing', questStep = true, level = f.level, minLevel = f.min_level, xp = f.xp,
                        source = 'Bundled quest facts', insidePickup = true}
                    have[q] = true
                end
            end
        end
    end
    return rows
end
-- ---------------------------------------------------------------- quests that shut each other off (zone-rings 30, 32)
-- A set: quests where each one shuts off every other (the data's eligibility.blockedQuests, read both ways; QuestieDB
-- Forever), found from the data for both factions. The one name written in is Bodley's (BODLEY): his four sets share
-- one title each yet are a real choice, as zone-rings 30 built them. Two kinds (ADR 0006, GLOSSARY Pick-one quest):
-- * A real choice (a Pick-one quest): the versions have different titles and all start on one ring, or all need the
--   same profession (the Leatherworking specialties); and Bodley's four sets. The player picks, as with Writs: GF never
--   picks. Before one is held, one "Pick one: Escape Through Force (Grove of the Ancients), Escape Through Stealth
--   (Grove of the Ancients)" row at the first giver on the ring they are on; no Trip just to choose.
-- * Copies (the same quest offered in several places, doubles from one giver, other ways into one chain): no row of
--   their own; each copy stays on its own ring, one pickup per giver, until any copy is taken.
-- For both, once any version is held or done GF plans only that one, and the others are gone for good: from the step
-- list here, and from everything that asks Main.lua's Q.Eligible (R.ShutOff), the Road to 60 included. Unpicked versions
-- of a real choice never count: the Pick-one row is no work of the Petal lock, the ring finish or the Band.
-- Two sets go past the data (zone-rings 33, owner 2026-12-14), written in by name like Bodley's:
-- * The Engineering school (Q4): the Gnome Engineering intros (3630, 3632, 3634, 3635, 3637) and the Goblin
--   Engineering intros (3526, 3629, 3633, 4181) are one real choice, Gnome named first ("Pick one: Gnome
--   Engineering (...), Goblin Engineering (...)"): a written set keeps its written order. The data has each school's
--   intros shut each other off and only the Pledge shut off the other school; the game would let a player do both.
-- * The Horde The Adventurer versions (Q5): 96638, 96652, 96656 and 96659 are copies of one quest. The data lists only
--   96656 and 96659 shutting off 96652 and 96638.
-- One set goes past the data (live-audit 32, owner 2026-12-15, "32 A"): Desolace's centaur clans. Magram Alliance and
-- Gelkis Alliance (Horde; Brutal Politics and Strange Alliance for the Alliance) are one real choice, Magram named
-- first ("Pick one: Magram Alliance (...), Gelkis Alliance (...)"). Each version heads a side: every quest that follows
-- it in the data (its prerequisites, walked down), and the side's Buying Friendship. Once a side is taken, the other
-- side's whole chain is gone for good, quests in the log included (A Conqueror's Crown costs 5000 Gelkis standing).
local WRITTEN_SETS = {
    {kind = 'choice', 3630, 3632, 3634, 3635, 3637, 3526, 3629, 3633, 4181},
    {kind = 'copies', 96638, 96652, 96656, 96659},
    {kind = 'choice', 1367, 1368, 1385, 1382, sides = {{1367, 1385, also = {94872}}, {1368, 1382, also = {94873}}}},
}
local writtenKind, writtenSides = {}, {}
-- Appends to `out` each quest of `list` not yet in `seen`.
local function appendNew(out, seen, list)
    for _, m in ipairs(list) do if not seen[m] then seen[m] = true; out[#out + 1] = m end end
end
local setMemo
local function blocked(q) local f = questFacts(q) return f and f.eligibility and f.eligibility.blockedQuests or EMPTY end
local function blocks(a, b)
    for _, x in ipairs(blocked(a)) do if x == b then return true end end
    return false
end
-- Every set, once: quest -> its set (sorted IDs; a written set in its written order). Quests joined by shutting each
-- other off, each way.
local function allSets()
    if setMemo then return setMemo end
    local data = ns.ForeverQuestData
    if not data then return EMPTY end   -- not loaded yet: nothing kept, so a later call finds the sets
    setMemo = {}
    for q in pairs(data.quests or EMPTY) do
        if type(q) == 'number' and not setMemo[q] and blocked(q)[1] then
            local set, stack, seen = {}, {q}, {[q] = true}
            while stack[1] do
                local x = table.remove(stack)
                set[#set + 1] = x
                for _, o in ipairs(blocked(x)) do
                    if not seen[o] and blocks(o, x) then seen[o] = true; stack[#stack + 1] = o end
                end
            end
            if set[2] then
                sort(set)
                for _, m in ipairs(set) do setMemo[m] = set end
            end
        end
    end
    -- The sets written in by name (zone-rings 33), each joined with the sets its quests already belong to (after the
    -- written ones, in their order).
    for _, w in ipairs(WRITTEN_SETS) do
        local set, seen = {}, {}
        appendNew(set, seen, w)
        for _, q in ipairs(w) do appendNew(set, seen, setMemo[q] or EMPTY) end
        for _, m in ipairs(set) do setMemo[m] = set end
        writtenKind[set] = w.kind
        if w.sides then writtenSides[set] = w.sides end
    end
    return setMemo
end
-- ---------------------------------------------------------------- sides of a written choice (live-audit 32)
-- Quest -> {set, side number} for every quest on a side: its heads, every quest that follows them in the data (any
-- prerequisite on the side, walked down) and the side's written extras.
local sideMemo
local function sideIndex()
    if sideMemo then return sideMemo end
    local data = ns.ForeverQuestData
    if not data then return EMPTY end
    allSets()
    local after = {}
    for q, f in pairs(data.quests or EMPTY) do
        for _, p in ipairs(type(q) == 'number' and type(f) == 'table' and f.prerequisites or EMPTY) do
            local pre = tonumber(p.pre)
            if pre then
                pre = math.abs(pre)
                after[pre] = after[pre] or {}
                after[pre][#after[pre] + 1] = q
            end
        end
    end
    sideMemo = {}
    for set, sides in pairs(writtenSides) do
        for n, side in ipairs(sides) do
            local stack = {}
            for _, q in ipairs(side) do stack[#stack + 1] = q end
            for _, q in ipairs(side.also or EMPTY) do sideMemo[q] = {set, n} end
            while stack[1] do
                local q = table.remove(stack)
                if not sideMemo[q] then
                    sideMemo[q] = {set, n}
                    for _, k in ipairs(after[q] or EMPTY) do stack[#stack + 1] = k end
                end
            end
        end
    end
    return sideMemo
end
-- The side a quest is on, as (set, side number), or nil.
function R.SideOf(q)
    local e = type(q) == 'number' and sideIndex()[q]
    if e then return e[1], e[2] end
end
-- The set a quest belongs to (quest IDs, the quest among them), or nil.
function R.ShutOffSet(q) return type(q) == 'number' and allSets()[q] or nil end
local function giverOf(q)
    local f = questFacts(q)
    local st = f and f.starts and f.starts[1]
    return st and st.kind == 'npc' and st.id or nil
end
local BODLEY = 16033
local function sideAllows(q, faction)
    local n = tonumber((questFacts(q) or EMPTY).side)
    return not ((n == 1 and faction ~= 'Alliance') or (n == 2 and faction ~= 'Horde'))
end
-- The player's faction's rings that pick a quest up (at a Hub or a Stop): quest -> {{map, hub name}, ...}.
local pickupIndex = setmetatable({}, {__mode = 'k'})
local function pickupsOf(q)
    local all = rings()
    if not all then return EMPTY end
    local index = pickupIndex[all]
    if not index then
        index = {}
        local function add(id, map, hub)
            index[id] = index[id] or {}
            for _, p in ipairs(index[id]) do if p[1] == map and p[2] == hub then return end end
            index[id][#index[id] + 1] = {map, hub}
        end
        for map, ring in pairs(all) do
            for _, h in ipairs(type(ring) == 'table' and ring.hubs or EMPTY) do
                for _, id in ipairs(h.pickup or EMPTY) do add(id, map, h.name) end
                for _, w in ipairs(h.work or EMPTY) do if w[2] == 'pickup' then add(w[1], map, h.name) end end
                for _, petal in ipairs(h.petals or EMPTY) do for _, st in ipairs(petal.stops or EMPTY) do
                    for _, w in ipairs(st.work or EMPTY) do if w[2] == 'pickup' then add(w[1], map, h.name) end end
                end end
            end
        end
        pickupIndex[all] = index
    end
    return index[q] or EMPTY
end
-- The versions of a set the player's faction can see.
local function versionsOf(set)
    local s, out = E.state, {}
    local faction = type(s) == 'table' and s.faction
    for _, q in ipairs(set) do if sideAllows(q, faction) then out[#out + 1] = q end end
    return out
end
local function titleOf(q) local f = questFacts(q) return f and f.title or ('quest ' .. q) end
-- Whether the versions have two titles or more (Escape Through Force / Stealth), not one (Camping 101, Bodley's).
local function manyTitles(versions)
    local first = versions[1] and titleOf(versions[1])
    for _, q in ipairs(versions) do if titleOf(q) ~= first then return true end end
    return false
end
-- 'choice' (a real choice, a Pick-one set) or 'copies', for the player's faction (its rings decide "one ring").
local kindMemo = setmetatable({}, {__mode = 'k'})
function R.SetKind(set)
    if type(set) ~= 'table' then return nil end
    local all = rings() or EMPTY
    local memo = kindMemo[all] or {}
    kindMemo[all] = memo
    if memo[set] then return memo[set] end
    if writtenKind[set] then memo[set] = writtenKind[set] return memo[set] end
    local versions, kind = versionsOf(set), 'copies'
    if versions[2] then
        local bodley, skill, sameSkill, common = true, nil, true, nil
        local reqs = ns.ForeverQuestData and ns.ForeverQuestData.professionRequirements or EMPTY
        for i, q in ipairs(versions) do
            bodley = bodley and giverOf(q) == BODLEY
            local req = reqs[q]
            if i == 1 then skill = req and req[1] end
            sameSkill = sameSkill and req ~= nil and req[1] == skill
            local maps = {}
            for _, p in ipairs(pickupsOf(q)) do if i == 1 or common[p[1]] then maps[p[1]] = true end end
            common = maps
        end
        if bodley or manyTitles(versions) and (next(common) ~= nil or sameSkill) then kind = 'choice' end
    end
    memo[set] = kind
    return kind
end
-- The Pick-one set (a real choice) a quest belongs to, or nil. Copies are not Pick-one quests.
function R.PickOneSet(q)
    local set = R.ShutOffSet(q)
    return set and R.SetKind(set) == 'choice' and set or nil
end
local function takenBy(s, q)
    if inLog(s, q) or s.completed and s.completed[q] then return true end
    local l = live(s, q)
    return l ~= nil and (l.rewarded == true or l.rewarded == 1)
end
-- A written choice with sides (the centaur clans): the side taken is the one with the most quests done, else the one
-- with a quest held (Magram's chain done to Gizmo for Warug, with Gelkis Alliance still in the log, keeps Magram); on a
-- tie the side written first (Magram). Returns that side's head the player took, else its head their faction sees.
local function sideTaken(set, s)
    local sides = writtenSides[set]
    local done, held = {}, {}
    for q, e in pairs(sideIndex()) do
        if e[1] == set then
            if inLog(s, q) then held[e[2]] = true
            elseif takenBy(s, q) then done[e[2]] = (done[e[2]] or 0) + 1 end
        end
    end
    local best
    for n in ipairs(sides) do if (done[n] or 0) > (best and done[best] or 0) then best = n end end
    if not best then for n in ipairs(sides) do if held[n] then best = n break end end end
    if not best then return nil end
    for _, q in ipairs(sides[best]) do if takenBy(s, q) then return q end end
    for _, q in ipairs(sides[best]) do if sideAllows(q, s.faction) then return q end end
    return sides[best][1]
end
-- The version of a set the player holds or has done (the one GF plans), or nil.
local function taken(set, s)
    if type(set) ~= 'table' or type(s) ~= 'table' then return nil end
    if writtenSides[set] then return sideTaken(set, s) end
    for _, m in ipairs(set) do if inLog(s, m) then return m end end
    for _, m in ipairs(set) do if takenBy(s, m) then return m end end
end
-- Whether a quest is on the side of a written choice the player didn't take (gone for good, held or not).
function R.SideLost(q, s)
    local set, n = R.SideOf(q)
    if not set or type(s) ~= 'table' then return false end
    local t = taken(set, s)
    if not t then return false end
    local _, tn = R.SideOf(t)
    return tn ~= n
end
-- The quests whose being held or done shuts a quest off: the other versions of its set, and every quest its own data
-- lists (eligibility.blockedQuests), whether or not that one shuts it off in return (zone-rings 33: one-way shut-offs
-- such as The New Horde by Cutting Teeth). Quests of the other faction are never held, so they never shut anything off.
local shutOffByMemo = {}
function R.ShutOffBy(q)
    if type(q) ~= 'number' or not ns.ForeverQuestData then return EMPTY end
    if shutOffByMemo[q] then return shutOffByMemo[q] end
    local out, seen = {}, {[q] = true}
    appendNew(out, seen, R.ShutOffSet(q) or EMPTY)
    appendNew(out, seen, blocked(q))
    shutOffByMemo[q] = out
    return out
end
-- Shut off for good: a quest that shuts it off is held or done, and this one isn't in the log (Main.lua's Q.Eligible
-- asks; so does the Road to 60). Abandoned again, it comes back.
function R.ShutOff(q, s)
    if type(q) ~= 'number' or type(s) ~= 'table' or inLog(s, q) then return false end
    if R.SideLost(q, s) then return true end
    for _, m in ipairs(R.ShutOffBy(q)) do if takenBy(s, m) then return true end end
    return false
end
-- One version's place. Versions of one title (Bodley's) are told apart by what they ask for, at zone-rings 30's place:
-- a summon's dungeon ("Kormok (Scholomance)"), else an open-world objective's zone ("Starbreeze Village Relic
-- (Winterspring)"). Versions with titles of their own by their title and where they start (zone-rings 32, Q3): the
-- giver's Hub, the one on the ring the player is on first ("Tribal Leatherworking (Thalanaar)"); a dungeon summon by
-- its dungeon. Either way, with no place of the first kind, the other.
-- The Hub on the ring `here` that picks the quest up, or nil.
local function hubHere(q, here)
    for _, p in ipairs(pickupsOf(q)) do if p[1] == here then return p[2] end end
end
local function startHub(q, here)
    local first = pickupsOf(q)[1]
    return hubHere(q, here) or first and first[2]
end
local function versionPlace(q, byTitle, here)
    local joined = R.JoinedDungeons(q)
    if joined then
        local run = ns.DungeonRunLine and select(2, ns.DungeonRunLine(q, joined[1]))
        local who = not byTitle and run and run.run:match('^Summon (.-) with') or titleOf(q)
        local where = joined[1]:gsub(':.*$', ''):gsub('^Lower ', ''):gsub('^Upper ', '')
        return format('%s (%s)', who, where)
    end
    local ev = ns.QuestLocationEvidence and ns.QuestLocationEvidence[q]
    local o = ev and ev.objectives and ev.objectives[1]
    local pt = o and o.points and asSpot(o.points[1])
    local all = rings()
    local ring = pt and all and all[R.HostMap(pt.mapID)]
    local zone = ring and ring.zone or pt and P.ZoneName(pt)
    if byTitle then zone = startHub(q, here) or zone else zone = zone or startHub(q, here) end
    local what = not byTitle and o and o.name or titleOf(q)
    return zone and format('%s (%s)', what, zone) or what
end
-- Versions with titles of their own name each title once: copies of one title (the Engineering school's intros, from
-- several trainers) by the one that starts on the ring the player is on, else the first.
local function onePerTitle(versions, here)
    local out, at = {}, {}
    for _, q in ipairs(versions) do
        local t = titleOf(q)
        if not at[t] then out[#out + 1] = q; at[t] = #out
        elseif hubHere(q, here) and not hubHere(out[at[t]], here) then out[at[t]] = q end
    end
    return out
end
function R.PickOneText(set, here)
    local places, versions = {}, versionsOf(set)
    if not versions[1] then versions = set end
    local byTitle = manyTitles(versions)
    if byTitle then versions = onePerTitle(versions, here) end
    for i, q in ipairs(versions) do places[i] = versionPlace(q, byTitle, here) end
    return 'Pick one: ' .. table.concat(places, ', ')
end
-- Applies the rule to the step list in place. A set with a version held or done: that version's steps alone stay.
-- With none: a real choice's pickups become one "Pick one" row (the pickup on the ring the player is on, else the
-- first; profession and level gates are Main.lua's, so a non-leatherworker has no pickup and no row); copies keep one
-- pickup per giver.
function R.PickOne(out, s)
    if type(out) ~= 'table' or type(s) ~= 'table' then return end
    local held, chosen, givers = {}, {}, {}
    local here = R.RingNow(s)
    local function setOf(row) return type(row) == 'table' and R.ShutOffSet(row.quest) end
    -- The real choices' rows: the one that stands for the set.
    for _, row in ipairs(out) do
        local set = setOf(row)
        if set and row.kind == 'accept' and R.SetKind(set) == 'choice' and not taken(set, s)
            and not R.ShutOff(row.quest, s) then
            local key, d = set[1], type(row.destination) == 'table' and row.destination
            local onRing = d and R.RingOf(row, d) == here
            if not chosen[key] or onRing and not chosen[key].onRing then chosen[key] = {row = row, onRing = onRing} end
        end
    end
    local n = 0
    for i = 1, #out do
        local row = out[i]
        out[i] = nil
        local set = setOf(row)
        -- A pickup a held or done quest shuts off (one way, zone-rings 33): gone, as Main.lua's Q.Eligible has it.
        local keep = not (row.kind == 'accept' and R.ShutOff(row.quest, s))
        -- The side of the centaur choice not taken: every step gone, the log's too (live-audit 32).
        if keep and R.SideLost(row.quest, s) then keep = false end
        if keep and set then
            local key = set[1]
            if held[key] == nil then held[key] = taken(set, s) or false end
            if held[key] then
                keep = row.quest == held[key]
            elseif R.SetKind(set) == 'choice' then
                keep = chosen[key] ~= nil and chosen[key].row == row
                if keep then
                    row.pickOne, row.title = set, R.PickOneText(set, here)
                    row.body = row.title .. '. Each one shuts off the others; take the one you want. GF plans only the one you hold.'
                end
            elseif row.kind == 'accept' then
                local g = key .. ':' .. tostring(giverOf(row.quest))
                keep = not givers[g]
                givers[g] = true
            end
        end
        if keep then n = n + 1; out[n] = row end
    end
end

-- ---------------------------------------------------------------- due dungeons (zone-rings 31, ADR 0008)
-- A dungeon is due from DUE_LEVELS below its lowest level until it is outleveled. Its quests: every one of its own the
-- character holds ("in hand") or can take now (faction, level, earlier steps done). Never counted: quests picked up
-- inside, quests started by a random drop (an item), paid-for and holiday quests.
local function pickedUpInside(name, q)
    for _, id in ipairs(R.InsidePickups()[name] or EMPTY) do if id == q then return true end end
    return false
end
local function canTake(q, f, s)
    if tonumber(f.min_level) and tonumber(f.min_level) > (tonumber(s.level) or 1) then return false end
    local planner = ns.ForeverQuestPlanner
    if planner and planner.Eligible then
        local ok, yes = pcall(planner.Eligible, q, s)
        return ok and yes and true or false
    end
    -- Without the planner (offline): earlier steps done.
    for _, p in ipairs(f.prerequisites or EMPTY) do
        if type(p.pre) == 'number' and p.pre > 0 and not p.breadcrumb and not (s.completed and s.completed[p.pre]) then return false end
    end
    return true
end
-- Where to pick a quest up: its giver's spot nearest the player by travel time, and the time; nil when GF places none.
local function giverSpot(q, f, s)
    local ev = ns.QuestLocationEvidence and ns.QuestLocationEvidence[q]
    local points = ev and ev.startPoints
    if not (type(points) == 'table' and points[1]) then
        local st = f.starts and f.starts[1]
        local data = ns.ForeverQuestData
        points = st and data and data.spawns and data.spawns[tostring(st.kind) .. ':' .. tostring(st.id)] or EMPTY
    end
    local speed = P.RunSpeed and P.RunSpeed(s) or 7
    local best, bestT
    for _, pt in ipairs(points) do
        local loc = asSpot(pt)
        if loc and loc.mapID and loc.mapID >= 1400 and loc.mapID < 1500 then
            local t = type(s.position) == 'table' and P.TravelSeconds(s.position, loc, speed, s.faction) or nil
            if not best or (t and (not bestT or t < bestT)) then best, bestT = loc, t end
        end
    end
    return best, bestT
end
local function sideOk(ref, f, s)
    local side = type(ref) == 'table' and ref.faction
    if side == 'Horde' or side == 'Alliance' then return side == s.faction end
    local n = tonumber(f.side)
    return not ((n == 1 and s.faction ~= 'Alliance') or (n == 2 and s.faction ~= 'Horde'))
end
-- Every due dungeon with quests for the character, in live-audit 06's dungeon order (P.SortDungeons): {name, dungeon,
-- held = {titles}, missing = {{quest, title, loc, zone, far (another continent), minutes}}, total}.
-- One due dungeon's quests: those in hand (its own quests and the steps of its series in the log) and those missing
-- (givers the player can reach and take now), or nil when it isn't due or has none.
local function dueEntry(name, d, s, here)
    local level = tonumber(s.level)
    local lo, hi = tonumber(d.lo), tonumber(d.hi)
    if not (level and lo) or level < lo - DUE_LEVELS or (hi and level > hi) then return nil end
    local planner = ns.ForeverQuestPlanner
    local e = {name = name, dungeon = d, held = {}, missing = {}}
    local seen = {}
    local function inLog(q)
        local live = s.quests and s.quests[q]
        return type(live) == 'table' and (live.inLog == true or live.inLog == 1)
    end
    for _, ref in ipairs(type(d.quests) == 'table' and d.quests or EMPTY) do
        local q = type(ref) == 'table' and tonumber(ref.id) or tonumber(ref)
        local f = q and questFacts(q)
        local seasonal = q and planner and planner.seasonalQuests and planner.seasonalQuests[q]
        if f and not seen[q] and not NEVER[q] and not seasonal and not f.repeatable and sideOk(ref, f, s)
            and not (s.completed and s.completed[q]) then
            seen[q] = true
            if inLog(q) then
                e.held[#e.held + 1] = f.title or ('quest ' .. q)
            elseif not startsWithItem(f) and not pickedUpInside(name, q) and not R.PickOneSet(q) and canTake(q, f, s) then
                local loc, t = giverSpot(q, f, s)
                local w = loc and P.World(loc)
                e.missing[#e.missing + 1] = {quest = q, title = f.title or ('quest ' .. q), loc = loc,
                    zone = loc and P.ZoneName(loc) or nil, far = here and w and here[1] ~= w[1] or false,
                    minutes = t and math.max(1, math.floor(t / 60 + 0.5)) or nil}
            end
        end
    end
    -- An earlier step of its series in the log is in hand too (Hidden Enemies before Ragefire Chasm's own quest).
    local chains = P.DungeonChains()
    for q in pairs(s.quests or EMPTY) do
        local c = type(q) == 'number' and not seen[q] and chains[q]
        if c and c.dungeon and c.dungeon.name == name and inLog(q) and not NEVER[q] then
            seen[q] = true
            local f = questFacts(q)
            e.held[#e.held + 1] = f and f.title or ('quest ' .. q)
        end
    end
    e.total = #e.held + #e.missing
    return e.total > 0 and e or nil
end
function R.DueDungeons(s)
    if type(s) ~= 'table' or not tonumber(s.level) then return {} end
    local out = {}
    local here = type(s.position) == 'table' and P.World(s.position)
    for name, d in pairs(P.DungeonFacts()) do
        out[#out + 1] = dueEntry(name, d, s, here)
    end
    P.SortDungeons(out, s, function(e) return e.dungeon, asSpot(e.dungeon.entrance), e.name end)
    return out
end
-- The same for one dungeon by name (the Dungeons tab's status), without walking every other dungeon.
function R.DueOne(name, s)
    if type(s) ~= 'table' or not tonumber(s.level) then return nil end
    local key = nameKey(name)
    for n, d in pairs(P.DungeonFacts()) do
        if nameKey(n) == key then
            return dueEntry(n, d, s, type(s.position) == 'table' and P.World(s.position))
        end
    end
end
-- At the entrance (zone-rings 31, Q5 C): within ticket 16's NEAR_ENTRANCE of a due dungeon's entrance, with no run under
-- way, its line rises to the top once. Not now puts it back under Later for this visit (R.notNow, by name), until the
-- player has walked well away from the entrance.
R.notNow = {}
function R.AtEntrance(s, e)
    local entrance = e and asSpot(e.dungeon.entrance)
    local dist = entrance and type(s) == 'table' and type(s.position) == 'table' and yards(s.position, entrance)
    if not dist or dist > NEAR_ENTRANCE * 3 then R.notNow[e and e.name or ''] = nil end
    return dist ~= nil and dist <= NEAR_ENTRANCE and not preparing() and not R.notNow[e.name]
end
function R.NotNow(name) if name then R.notNow[name] = true end end

-- ---------------------------------------------------------------- the Dungeon run (zone-rings 31, Q3, Q4, Q7)
-- Main.lua's Prepare Quests, once its steps are built: the run leads the list in one route. First the fetch stops (its
-- steps before the run away from the entrance's zone: givers and earlier steps, other continents included), in route
-- order from where the player stands; then the steps in the entrance's zone (pickups, outdoor objectives); then
-- "Run <dungeon>", its notes and the steps inside. Hand-ins after the run and everything else follow as they were.
-- Returns the list and the number of rows in the run.
local function routeOf(list, from, s)
    local speed, out = P.RunSpeed and P.RunSpeed(s) or 7, {}
    local left = {}
    for i, r in ipairs(list) do left[i] = r end
    while left[1] do
        -- A quest's objectives and hand-in come after its pickup.
        local pending = {}
        for _, r in ipairs(left) do if r.kind == 'accept' and r.quest then pending[r.quest] = true end end
        local bi, bt
        for i, r in ipairs(left) do
            if r.kind == 'accept' or not (r.quest and pending[r.quest]) then
                local t = from and P.TravelSeconds(from, r.destination, speed, s.faction) or huge
                if not bi or t < bt then bi, bt = i, t end
            end
        end
        local r = table.remove(left, bi or 1)
        out[#out + 1], from = r, r.destination
    end
    return out, from
end
function R.RunOrder(rows, s, name)
    local d = P.DungeonFacts()[name]
    local entrance = d and asSpot(d.entrance)
    local fetch, near, run, wayOut, rest = {}, {}, {}, {}, {}
    for _, row in ipairs(rows) do
        local prep = type(row) == 'table' and row.dungeonPrep
        if prep and (row.kind == 'dungeonRun' or row.kind == 'information' or row.dungeonPrepPhase == 'During') then
            if row.kind == 'dungeonRun' then table.insert(run, 1, row) else run[#run + 1] = row end
        elseif prep and row.kind == 'turnin' and R.OnTheWayOut(row.destination, entrance) then
            wayOut[#wayOut + 1] = row   -- a hand-in beside the entrance (Bodley, zone-rings 30): the run's last rows
        elseif prep and row.dungeonPrepPhase ~= 'After' and not row.dungeonPrepDeferred and type(row.destination) == 'table' then
            if entrance and row.destination.mapID == entrance.mapID then near[#near + 1] = row else fetch[#fetch + 1] = row end
        else
            rest[#rest + 1] = row
        end
    end
    -- In the entrance's zone the pickups go first, so every quest is in hand for its outdoor steps.
    local pickups, steps = {}, {}
    for _, r in ipairs(near) do if r.kind == 'accept' then pickups[#pickups + 1] = r else steps[#steps + 1] = r end end
    local pos = type(s) == 'table' and s.position
    local out, at = {}, nil
    fetch, at = routeOf(fetch, pos, s)
    pickups, at = routeOf(pickups, at or pos, s)
    steps = routeOf(steps, at or pos, s)
    for _, list in ipairs({fetch, pickups, steps, run, wayOut, rest}) do for _, r in ipairs(list) do out[#out + 1] = r end end
    return out, #fetch + #near + #run + #wayOut
end
-- Whether a hand-in spot stands beside a dungeon's entrance, so it is made on the way out of the run (Bodley in
-- Blackrock Mountain, beside the Blackrock Spire and Depths doors; zone-rings 30, Q4).
local WAY_OUT_YARDS = 600
function R.OnTheWayOut(dest, entrance)
    local dist = type(dest) == 'table' and type(entrance) == 'table' and yards(dest, entrance)
    return dist ~= nil and dist <= WAY_OUT_YARDS
end
-- A quest's hand-in spot (its ender's spot nearest the dungeon's entrance), or nil.
local function endSpot(q, near)
    local f = questFacts(q)
    local en = f and f.ends and f.ends[1]
    local ev = ns.QuestLocationEvidence and ns.QuestLocationEvidence[q]
    local points = ev and type(ev.endPoints) == 'table' and ev.endPoints[1] and ev.endPoints
    local data = ns.ForeverQuestData
    points = points or en and data and data.spawns and data.spawns[tostring(en.kind) .. ':' .. tostring(en.id)] or EMPTY
    local best, bestD
    for _, pt in ipairs(points) do
        local loc = asSpot(pt)
        local dist = loc and near and yards(loc, near)
        if dist and (not bestD or dist < bestD) then best, bestD = loc, dist end
    end
    return best
end
-- After leaving the dungeon the run stays on while a quest of it is ready to hand in beside the entrance (Main.lua's
-- P.Refresh): the hand-in is the run's last row, then the run ends. `ids` = the run's quests (Main.lua's plan.nodes).
function R.WayOutPending(ids, s, name)
    local d = P.DungeonFacts()[name]
    local entrance = d and asSpot(d.entrance)
    if not entrance or type(s) ~= 'table' then return false end
    -- Gone from the mountain (flown off, hearthed) without the hand-in: the run ends; the hand-in waits for a Trip.
    local pos = asSpot(s.position)
    if pos then
        local away = yards(pos, entrance)
        if not away or away > 2 * WAY_OUT_YARDS then return false end
    end
    for q in pairs(ids or EMPTY) do
        local l = type(q) == 'number' and live(s, q)
        if l and inLog(s, q) and (l.ready == true or l.ready == 1)
            and R.OnTheWayOut(endSpot(q, entrance), entrance) then return true end
    end
    return false
end

-- Skip on a fetch step of the run under way (Q7): "not this run": that quest drops out of the run, and the route starts
-- at the next stop. A later Capital visit can still pick it up. True when the step was one (Main.lua's P.Skip).
function R.SkipFromRun(row)
    local g = E.db and E.db.dungeonPrepGoal
    if not (type(g) == 'table' and not g.paused and type(row) == 'table' and row.dungeonPrep and type(row.quest) == 'number'
        and row.kind == 'accept') then return false end
    g.skipped = type(g.skipped) == 'table' and g.skipped or {}
    g.skipped[row.quest] = true
    return true
end
-- The run's steps without the quests skipped from it.
function R.DropSkipped(rows)
    local g = E.db and E.db.dungeonPrepGoal
    local skipped = type(g) == 'table' and type(g.skipped) == 'table' and g.skipped
    if not skipped then return rows end
    local out = {}
    for _, row in ipairs(rows) do
        if not (type(row) == 'table' and row.dungeonPrep and skipped[row.quest]) then out[#out + 1] = row end
    end
    return out
end

-- Why a dungeon's quest is never one of Prepare's fetch stops: 'never' (paid-for or holiday: never planned), 'drop'
-- (started by an item that drops), else nil. The Road to 60's dungeon line uses it too (QuestRoadmap.lua).
function R.NotFetched(q)
    local planner = ns.ForeverQuestPlanner
    if NEVER[q] or planner and planner.seasonalQuests and planner.seasonalQuests[q] then return 'never' end
    if startsWithItem(questFacts(q)) then return 'drop' end
end
-- "Bring the End (Undercity, other continent, about 15 min)".
function R.MissingText(m)
    local parts = {}
    if m.zone then parts[#parts + 1] = m.zone end
    if m.far then parts[#parts + 1] = 'other continent' end
    if m.minutes then parts[#parts + 1] = format('about %d min', m.minutes) end
    return #parts > 0 and format('%s (%s)', m.title, table.concat(parts, ', ')) or m.title
end

-- QuestPlan's P.Apply, inside a dungeon: takes that dungeon's steps out of the list (they are no part of the plan)
-- and returns them in order, hand-ins first, then pickups, then objectives; nil outside. Adds a pickup step for each
-- quest the dungeon gives out inside that the character can take now (R.InsidePickups).
function R.TakeInside(out, s)
    local here = R.Inside(s)
    if not here then return nil end
    for _, row in ipairs(insidePickups(out, s, here)) do out[#out + 1] = row end
    local taken, kept = {}, {}
    -- Annora inside Uldaman: a step of the run when Artisan Enchanting is due (crafting plan ticket 10).
    for _, row in ipairs(ns.ProfessionTrips and ns.ProfessionTrips.InsideRows(here) or NONE) do taken[#taken + 1] = row; row._insideAt = 0 end
    for i, row in ipairs(out) do
        local d = type(row) == 'table' and (row.questStep or row.groupObjectives) and not row.dungeonPrep and R.StepDungeon(row, true)
        if d and here[d.name] then
            row.insideStep, row._insideAt = d.name, i
            taken[#taken + 1] = row
        else
            kept[#kept + 1] = row
        end
    end
    if not taken[1] then return nil end
    for i = 1, math.max(#out, #kept) do out[i] = kept[i] end
    sort(taken, function(a, b)
        local ka, kb = KIND_ORDER[a.kind] or 4, KIND_ORDER[b.kind] or 4
        if ka ~= kb then return ka < kb end
        return a._insideAt < b._insideAt
    end)
    return taken
end
-- The Run step of a Dungeon run (Main.lua's Prepare Quests; zone-rings 31), ahead of time: "Plan: inside Ragefire
-- Chasm: hand in Searching for the Lost Satchel; Testing an Enemy's Strength." (the steps waiting for that run,
-- QuestPlan's P.awaiting), and Annora on an Uldaman run (crafting plan ticket 10). Takes a block with b.dungeon, or a
-- dungeon's name.
function R.InsideLine(b)
    local name = type(b) == 'string' and b or b and b.critical and b.dungeon and b.dungeon.name
    local list = name and P.awaiting and P.awaiting[name]
    local lines = {}
    if list and list.titles[1] then lines[#lines + 1] = format('Plan: inside %s: %s.', name, table.concat(list.titles, '; ')) end
    local annora = name and ns.ProfessionTrips and ns.ProfessionTrips.DungeonLine(name)
    if annora then lines[#lines + 1] = annora end
    -- Named Seeds inside it the character can still take: "Gnomeregan may drop: Grime-Encrusted Ring (10%)." (zone-rings
    -- 28, Q2); never a fetch step.
    local drops = name and R.SeedDrops(name)
    if drops then lines[#lines + 1] = drops end
    return lines[1] and table.concat(lines, ' ') or nil
end

-- ---------------------------------------------------------------- Completionist (live-audit 17)
-- The Completionist journey works the zone the player chose by going there (owner, 2026-12-11): the ring of the zone
-- they stand in (a Capital, or a zone whose Petals another ring carries, counts as that ring), or of the Petal they are
-- locked into while it is under way (zone-rings 26). Gray quests count. That ring leads while it has anything the
-- player can take now (it has a block in the plan): the Band never pulls them to another ring, and nothing plans a
-- return to a ring already left (no saved place, no finished lock). Off every ring the Band picks, as for Leveling.
-- R.ZoneTarget: the ring map Completionist works now, or nil (Leveling, or off every ring).
function R.ZoneTarget(s)
    if not completionist() or type(s) ~= 'table' then return nil end
    local lock = currentLock()
    if lock and not lock.done then return lock.map end
    local pos = s.position
    local map = type(pos) == 'table' and R.HostMap(pos.mapID)
    if map and R.Has(map) then return map end
end
-- A ring's block before R.Explode (b.ring), or one of its Petals after it (b.ringData); never a bag run.
local function ringBlock(b) return (b.ring or b.ringData) and not b.bagRun end
-- For a plan from scratch (QuestPlan's P.Build): the index in `blocks` of the ring Completionist works; or nil and
-- that ring's map when it has nothing the player can take now (Zone complete); nil, nil off every ring.
function R.CompletionistRing(blocks, s)
    local function find(map)
        for i, b in ipairs(blocks or NONE) do
            if ringBlock(b) and b.mapID == map and not onlyPicks(b) then return i end
        end
    end
    local target = R.ZoneTarget(s)
    if not target then return nil, nil end
    local i = find(target)
    if i then return i end
    -- Locked into a Petal with nothing left in it to take: the zone the player is in.
    local pos = s.position
    local here = R.HostMap(type(pos) == 'table' and pos.mapID or nil)
    if here ~= target and R.Has(here) then
        i = find(here)
        if i then return i end
        target = here
    end
    return nil, target
end
-- The quests of a ring (questSet) among the player's steps.
local function zoneQuests(set, rows)
    local held = {}
    for _, row in ipairs(rows or NONE) do
        if type(row.quest) == 'number' and set[row.quest] then held[row.quest] = true end
    end
    return held
end
-- Kept with the order held (QuestPlan's P.locked.zone): the ring Completionist works, and which of its quests the
-- player's steps held when the order was made. nil on Leveling or off every ring.
function R.ZoneMark(rows, s)
    local target = R.ZoneTarget(s)
    if not target then return nil end
    return {map = target, quests = zoneQuests(questSet(target) or NONE, rows)}
end
-- Stage 2 (QuestPlan's S2.decision): plan afresh for Completionist when the order held was made for another zone than
-- the one they work now (the zone just entered leads), or, while that zone's ring is not the order under way (Zone
-- complete), when it has a quest of theirs it didn't have then (a level-up opens one). On their ring the Hub rules
-- decide as for anyone (R.Decide). Never inside a dungeon: the order under way waits for them.
function R.ZoneMoved(lock, rows, s)
    local target = R.ZoneTarget(s)
    if not target or R.Inside(s) then return false end
    local mark = lock.zone
    if not mark or mark.map ~= target then return true end
    local first = lock.plan and lock.plan.blocks and lock.plan.blocks[1]
    if first and ringBlock(first) and first.mapID == target then return false end
    for q in pairs(zoneQuests(questSet(target) or NONE, rows)) do
        if not mark.quests[q] then return true end
    end
    return false
end
-- The quests a ring opens above the player's level that they could take once there: how many open first, and at which
-- level (the lowest one above theirs). Never the real-money quests or holiday quests; a Class trip's quests aren't
-- the ring's. Kept per ring and level until the quests done change (it runs on every pass while a zone is complete).
local laterMemo = {}
local function openLater(map, s)
    local done = 0
    for _ in pairs(s.completed or NONE) do done = done + 1 end
    local key = format('%s:%s:%d', tostring(map), tostring(s.level), done)
    if laterMemo.key == key then return laterMemo.count, laterMemo.level end
    local all = rings()
    local ring = all and all[map]
    local level, seen, count, opensAt = tonumber(s.level) or 0, {}, 0, nil
    local planner = ns.ForeverQuestPlanner
    local holiday = planner and planner.seasonalQuests or NONE
    local function countPickup(q)
        if type(q) ~= 'number' or seen[q] or NEVER[q] or holiday[q] or R.ClassQuest(q) then return end
        seen[q] = true
        local f = questFacts(q)
        local lv = f and tonumber(f.min_level)
        if not lv or lv <= level or f.catalogOnly or f.notOnForever or s.completed and s.completed[q] then return end
        -- Whether the character could take it at that level (faction, class, race, chain): Main.lua's Q.Eligible.
        if planner and planner.Eligible then
            local ok, yes = pcall(planner.Eligible, q, setmetatable({level = lv}, {__index = s}))
            if not (ok and yes == true) then return end
        end
        if not opensAt or lv < opensAt then count, opensAt = 1, lv elseif lv == opensAt then count = count + 1 end
    end
    local function stopPickups(work) for _, w in ipairs(work or NONE) do if w[2] == 'pickup' then countPickup(w[1]) end end end
    for _, h in ipairs(type(ring) == 'table' and ring.hubs or NONE) do
        for _, q in ipairs(h.pickup or NONE) do countPickup(q) end
        stopPickups(h.work)
        for _, petal in ipairs(h.petals or NONE) do for _, st in ipairs(petal.stops or NONE) do stopPickups(st.work) end end
    end
    laterMemo.key, laterMemo.count, laterMemo.level = key, count, opensAt
    return count, opensAt
end
-- Zone complete: the Completionist's ring has nothing they can take now. A note row naming the Band's next ring (the
-- first ring of the plan, which GF plans after the note) as a suggestion, and how many quests open later there; nil
-- while the ring has work. One note per zone: skipping Durotar's never hides The Barrens'.
function R.ZoneNote(blocks, s)
    if not completionist() then return nil end
    local i, map = R.CompletionistRing(blocks, s)
    if i or not map then return nil end
    local name = rings()[map].zone or 'This zone'
    local nextName
    for _, b in ipairs(blocks or NONE) do
        if ringBlock(b) and b.ringData and b.mapID ~= map then nextName = b.ringData.zone break end
    end
    -- No trip on another ring at all: the Road to 60's next ring, the one the "Next:" card names (live-audit 11).
    if not nextName and P.RoadNextRing then
        local c = P.RoadNextRing(s, P.last, map, true)
        nextName = c and c.zone
    end
    local count, opensAt = openLater(map, s)
    local parts = {}
    if count > 0 then parts[1] = format('%d %s at level %d.', count, count == 1 and 'quest opens' or 'quests open', opensAt) end
    parts[#parts + 1] = nextName and format('Next: %s? Go there, or to any zone you like: GF works the zone you are in.', nextName)
        or 'Go to any zone you like: GF works the zone you are in.'
    return {id = 'gf-plan:zone-complete:' .. map, zoneComplete = true, kind = 'information', category = 'Questing',
        title = count > 0 and format('%s: done for now', name) or format('%s complete', name),
        body = table.concat(parts, ' '), questStep = false}
end

-- ---------------------------------------------------------------- a ticked Holiday (holiday rings ticket 05)
-- A Holiday the player ticked in GF's options (saved as holidays[name]) that is live (Main.lua's Q.SeasonalAvailable:
-- the calendar, or live proof for the marked quests) and has a doable Stop on its ring (HolidayRings.lua, the player's
-- faction; the Darkmoon Faire's ring at the site the calendar names) starts at the next Hub, never mid-Petal; off a
-- Zone ring it starts at once. It is its own trip, first in the plan: the current Leg's doable work as rows in the Leg's
-- order (the Leg on the player's continent first, else the ring's order), with one heading and progress on the card
-- ("Lunar Festival · Kalimdor · 23/41 Elders"). Doable: not done (the game's quest-completed flags), the quest's level
-- met, live; a repeatable quest (Faire prizes, decks) only with every item it asks for in the bags. Unticked, ended or
-- with nothing doable left, it lets go at once and the plan goes on. Several live at once (ticket 07): the rarest first,
-- yearly Holidays (the one ending sooner first), then Scourge Invasion, the Darkmoon Faire and the Fishing Extravaganza;
-- they run back to back, the one under way finishing first, and it is ahead of Critical quests and Gathering trips (its
-- trip goes first in the plan).
-- Going back (ticket 06): starting at a Hub saves a Return point (that Hub and the Petal the ring was about to do); when
-- the Holiday is over the plan goes straight back there, with a flight row when flying is quicker on the same continent.
-- Nowhere else (ticket 08): a holiday quest is a step only as one of the current Leg's rows.
-- How many of an item the bags hold (holiday errands, Seeds).
local function itemCount(id)
    local count = C_Item and C_Item.GetItemCount or GetItemCount
    return tonumber(E.Call(count, id)) or 0
end
-- Items a quest needs that are made or bought, never found out in the world (zone-rings 30, item 6): a Hub errand,
-- never a Stop. Final Preparations' Flask of Supreme Power is an Alchemy potion. The quest's step says so until one is
-- in the bags.
local HUB_ERRAND_ITEMS = {
    [8994] = {item = 13512, text = 'Flask of Supreme Power: make it (Alchemy) or buy it at the auction house, a Hub errand'},
}
function R.HubErrandText(q) local e = HUB_ERRAND_ITEMS[q] return e and e.text or nil end
function R.HubErrands(out)
    for _, row in ipairs(type(out) == 'table' and out or NONE) do
        local e = type(row) == 'table' and row.kind == 'objective' and HUB_ERRAND_ITEMS[row.quest]
        if e and itemCount(e.item) < 1 and row.hubErrand ~= e.text then
            row.hubErrand = e.text
            row.body = (type(row.body) == 'string' and row.body ~= '' and (row.body .. '\n') or '') .. e.text .. '.'
        end
    end
end
do
local FAIRE = 'Darkmoon Faire'
local FAIRE_SITE = {elwynn = 1429, mulgore = 1412}
local IS_FAIRE_SITE = {}
for _, map in pairs(FAIRE_SITE) do IS_FAIRE_SITE[map] = true end
local PROGRESS_UNIT = {['Lunar Festival'] = 'Elders'}
-- Every other Holiday is yearly (1).
local RARITY = {['Scourge Invasion'] = 2, [FAIRE] = 3, ['Stranglethorn Fishing Extravaganza'] = 4}
local FAIRE_PROOF_SECONDS = 7 * 24 * 3600
-- The calendar's Darkmoon Faire entries (Main.lua's holidayIDs).
local FAIRE_EVENTS = {[1] = true, [263] = true, [264] = true, [374] = true, [375] = true}
local NEARBY_FLAGS = {'localQuestPickup', 'localQuestTurnIn', 'starterTurnIn', 'localCampIntro'}
local WORK_ROW = {pickup = {'accept', 'fq:%d:accept:0', 'Accept %s'}, turnin = {'turnin', 'fq:%d:turnin:0', 'Turn in %s'}}
local OBJECTIVE_ROW = {'objective', 'fq:%d:objective:all', '%s'}
R.holiday = nil
local function ticked(name)
    local d = E.db
    return d ~= nil and type(d.holidays) == 'table' and d.holidays[name] == true
end
local function questLive(q)
    local Q = ns.ForeverQuestPlanner
    if not (Q and Q.SeasonalAvailable) then return false end
    local ok, yes = pcall(Q.SeasonalAvailable, q)
    return ok and yes == true
end
local function holidayLive(name)
    local list = ns.HolidayQuestData
    for _, q in ipairs(list and list.holidays and list.holidays[name] or NONE) do if questLive(q) then return true end end
    return false
end
-- Ticket 08: a holiday quest (Main.lua's Q.seasonalQuests) is a step only as one of the Holiday's own rows
-- (row._holiday). Whatever else brought it (an NPC offering it, a zone loop, the quest log, a dungeon's steps, another
-- Leg or an unticked Holiday) leaves the step list.
function R.DropHolidayQuests(out)
    local Q = ns.ForeverQuestPlanner
    local holiday = Q and Q.seasonalQuests
    if not holiday then return end
    local n = 0
    for i = 1, #out do
        local row = out[i]
        out[i] = nil
        local stray = type(row) == 'table' and holiday[row.quest] and not row._holiday
        if not stray then
            n = n + 1
            out[n] = row
        end
    end
end
local function siteIn(text)
    if type(text) ~= 'string' then return nil end
    text = text:lower()
    for word, map in pairs(FAIRE_SITE) do if text:find(word, 1, true) then return map end end
end
local function now() return type(time) == 'function' and time() or nil end
-- Where the Darkmoon Faire is: the calendar entry's picture names Elwynn or Mulgore. Failing that, a Faire quest window
-- open in Elwynn Forest or Mulgore proves the site for the Faire's week. Nil while unknown.
function R.FaireSite(s)
    local calendar, clock = C_Calendar, C_DateAndTime
    local today = clock and E.Call(clock.GetCurrentCalendarTime)
    local month = calendar and E.Call(calendar.GetMonthInfo, 0)
    if type(today) == 'table' and type(month) == 'table' and tonumber(today.year) and tonumber(month.year) then
        local offset, d = (today.year - month.year) * 12 + today.month - month.month, today.monthDay
        for i = 1, tonumber(E.Call(calendar.GetNumDayEvents, offset, d)) or 0 do
            local day = E.Call(calendar.GetDayEvent, offset, d, i)
            if type(day) == 'table' and day.calendarType == 'HOLIDAY' then
                local info = E.Call(calendar.GetHolidayInfo, offset, d, i)
                local name = type(info) == 'table' and type(info.name) == 'string' and info.name or ''
                local site = (FAIRE_EVENTS[tonumber(day.eventID) or 0] or name:find('Darkmoon', 1, true))
                    and (siteIn(type(info) == 'table' and info.texture) or siteIn(day.iconTexture))
                if site then return site end
            end
        end
    end
    local q = tonumber(E.Call(GetQuestID))
    local here = type(s) == 'table' and type(s.position) == 'table' and s.position.mapID
    local Q = ns.ForeverQuestPlanner
    if q and Q and Q.seasonalQuests and Q.seasonalQuests[q] == FAIRE and here and IS_FAIRE_SITE[here] and E.db then
        E.db.faireSite = {map = here, at = now()}
    end
    local proof = E.db and E.db.faireSite
    local t = now()
    if type(proof) == 'table' and proof.map and (not t or not proof.at or t - proof.at < FAIRE_PROOF_SECONDS) then return proof.map end
    return nil
end
local function ringFor(name, s)
    local all = ns.HolidayRings
    local r = all and type(all[name]) == 'table' and all[name][s.faction]
    if r and r.sites then
        local site = R.FaireSite(s)
        return site and r.sites[site] or nil
    end
    return r or nil
end
local function haveItems(f)
    for _, o in ipairs(f.objectives or NONE) do
        if o.kind == 'item' and itemCount(o.target) < (tonumber(o.count) or 1) then return false end
    end
    return true
end
local function ready(s, q) local l = live(s, q) return l ~= nil and (l.ready == true or l.ready == 1) end
-- The work at a Stop the character can do now.
local function doable(w, s)
    local q, kind, item = w[1], w[2], w[3]
    local f = questFacts(q)
    if not f or finished(s, q) and not f.repeatable then return false end
    local inlog = inLog(s, q)
    if kind == 'pickup' then
        if inlog or not questLive(q) or (tonumber(f.min_level) or 0) > (tonumber(s.level) or 0) or not eligible(q, s) then return false end
        if item and itemCount(item) < 1 then return false end
        return not f.repeatable or haveItems(f)
    elseif kind == 'turnin' then
        return inlog and (ready(s, q) or f.repeatable == true and haveItems(f))
    end
    return inlog and not ready(s, q)
end
local function legWork(leg, s)
    local out = {}
    for si, st in ipairs(leg.stops) do
        for _, w in ipairs(st.work) do if doable(w, s) then out[#out + 1] = {stop = st, si = si, w = w} end end
    end
    return out
end
-- "23/41 Elders": the Leg's quests done, of those the character can do (repeatables never count).
local function progress(name, leg, s)
    local seen, done, total = {}, 0, 0
    for _, st in ipairs(leg.stops) do
        for _, w in ipairs(st.work) do
            local q, f = w[1], questFacts(w[1])
            if f and not seen[q] and not f.repeatable then
                seen[q] = true
                if finished(s, q) then done, total = done + 1, total + 1
                elseif (tonumber(f.min_level) or 0) <= (tonumber(s.level) or 0) then total = total + 1 end
            end
        end
    end
    if total == 0 then return nil end
    return format('%d/%d %s', done, total, PROGRESS_UNIT[name] or 'quests')
end
-- The Holidays (only those `keep` accepts, when given) in the order above. A yearly Holiday's end is Main.lua's
-- Q.HolidayEnds (from the calendar); one the calendar doesn't show comes after the others. Ties keep the options order.
function R.HolidayOrder(keep)
    local list = ns.HolidayQuestData
    local Q = ns.ForeverQuestPlanner
    local holidayEnds = Q and Q.HolidayEnds
    local names, optionIndex, ends = {}, {}, {}
    for i, name in ipairs(list and list.order or NONE) do
        if not keep or keep(name) then
            names[#names + 1], optionIndex[name] = name, i
            local ok, t = false, nil
            if holidayEnds then ok, t = pcall(holidayEnds, name) end
            ends[name] = ok and tonumber(t) or huge
        end
    end
    if names[2] then
        sort(names, function(a, b)
            local ra, rb = RARITY[a] or 1, RARITY[b] or 1
            if ra ~= rb then return ra < rb end
            if ra == 1 and ends[a] ~= ends[b] then return ends[a] < ends[b] end
            return optionIndex[a] < optionIndex[b]
        end)
    end
    return names
end
-- The Holiday to do now, or nil: {name, leg, work = the Leg's doable work in order, heading}.
function R.HolidayNow(s)
    if type(s) ~= 'table' or not s.faction then return nil end
    local here = type(s.position) == 'table' and E.World(s.position.mapID, s.position.x, s.position.y)
    local order = R.HolidayOrder(ticked)
    -- The Holiday under way finishes first; one that goes live or is ticked meanwhile waits for it (owner, 2026-12-07).
    local underway = E.db and E.db.holidayUnderway
    for i = 2, #order do
        if order[i] == underway then table.insert(order, 1, table.remove(order, i)) break end
    end
    for _, name in ipairs(order) do
        local ring = holidayLive(name) and ringFor(name, s)
        if ring then
            local pick, pickWork
            for _, leg in ipairs(ring.legs or NONE) do
                local work = legWork(leg, s)
                if work[1] then
                    local st = leg.stops[1]
                    local same = here and st and E.World(st.mapID, st.x, st.y) == here
                    if not pick or same and not pick.same then pick, pickWork = {leg = leg, same = same}, work end
                    if same then break end
                end
            end
            if pick then
                local p = progress(name, pick.leg, s)
                return {name = name, leg = pick.leg, work = pickWork,
                    heading = name .. ' · ' .. tostring(pick.leg.name) .. (p and (' · ' .. p) or '')}
            end
        end
    end
    return nil
end
-- QuestPlan's P.Apply, before planning: the Holiday under way (or one that may start here: at a Hub, or off any Zone
-- ring) puts its current Leg's doable work first, as rows in the Leg's order (row._holiday = its name). Rows the
-- planner already has for that work are taken over (moved to the Leg's Stop, no longer "do it now" for being near).
local function takeHolidayRows(out, s)
    R.holidayStart = nil
    -- A row kept from an earlier pass is the planner's again until the Holiday takes it below.
    for _, row in ipairs(out) do if type(row) == 'table' then row._holiday, row._holidayAt = nil, nil end end
    local h = R.HolidayNow(s)
    local was = E.db and E.db.holidayUnderway
    R.holiday = nil
    if not h then
        if E.db then E.db.holidayUnderway = nil end
        return
    end
    if was ~= h.name then
        -- Following a ring (or about to resume one in its zone), it waits for a Hub; off a ring it starts at once.
        local pos = type(s.position) == 'table' and s.position
        local first = R.UnderWay(P.locked and P.locked.plan)
        -- Alterac (on the Hillsbrad ring via Tarren Mill) and a Capital (on its Host Zone's ring) count as on a ring
        -- (live-audit 10, zone-rings 27).
        local onRing = first and first.ringHub or not first and pos and R.Has(R.HostMap(pos.mapID))
        if onRing and not R.HubAt(pos) then return end
        if E.db then
            E.db.holidayUnderway = h.name
            -- Started at a Hub of the ring followed: the plan made now saves the Return point (ticket 06).
            local hub = R.HubAt(pos)
            if hub and not E.db.holidayReturn then R.holidayStart = {map = R.HostMap(pos.mapID), hub = hub} end
        end
    end
    R.holiday = h
    local byId, data = {}, ns.ForeverQuestData
    for i = #out, 1, -1 do
        local row = out[i]
        if type(row) == 'table' and row.id then byId[row.id] = row end
    end
    local mine, taken = {}, {}
    for n, x in ipairs(h.work) do
        local q, kind = x.w[1], x.w[2]
        local shape = WORK_ROW[kind] or OBJECTIVE_ROW
        local id = format(shape[2], q)
        local st = x.stop
        local f = data and data.quests and data.quests[q]
        local title = f and f.title or ('quest ' .. q)
        local dest = {mapID = st.mapID, x = st.x, y = st.y, name = title}
        local row = byId[id]
        if not row then
            row = {id = id, quest = q, kind = shape[1], title = format(shape[3], title), body = format(shape[3], title),
                category = 'Questing', questStep = true, level = f and f.level, source = 'Bundled quest facts'}
        end
        if not taken[row] then
            taken[row] = true
            row.destination, row.zone = dest, P.ZoneName and P.ZoneName(dest) or nil
            row._holiday, row._holidayAt, row._questRisk = h.name, n, nil
            for _, flag in ipairs(NEARBY_FLAGS) do row[flag] = nil end
            if (row._priority or 0) >= 1100 then row._priority = 1000 end
            mine[#mine + 1] = row
        end
    end
    -- The planner's other rows for the same work (an objective's per-slot rows) wait behind the Holiday's.
    local kept = {}
    for _, row in ipairs(out) do if not taken[row] then kept[#kept + 1] = row end end
    for i = 1, #mine + #kept do out[i] = mine[i] or kept[i - #mine] end
end
function R.HolidayRows(out, s)
    takeHolidayRows(out, s)
    R.DropHolidayQuests(out)
end
-- QuestPlan: the Holiday's rows are its trip, whatever their XP or level colour (row._holiday).
function R.HolidayBlock(make)
    local h = R.holiday
    if not h then return nil end
    local b = make(h.work[1].stop.mapID, h.name)
    b.holiday, b.holidayHeading, b.siblingOf = h.name, h.heading, {}
    return b
end
function R.TakeHoliday(b, st)
    b.stops[#b.stops + 1] = st
    b.quests[st.row.quest] = true
    b.work = b.work + (st.work or 0)
end
-- The Holiday's trip keeps the Leg's order: no reordering by travel.
function R.RouteHoliday(b, start, speed, faction)
    if not b.holiday then return false end
    sort(b.stops, function(x, y) return (x.row._holidayAt or 0) < (y.row._holidayAt or 0) end)
    local travel, from = 0, start
    b.route = {}
    for _, st in ipairs(b.stops) do
        b.route[#b.route + 1] = st
        if from and st.loc then travel = travel + (P.TravelSeconds(from, st.loc, speed, faction) or 0) end
        from = st.loc or from
    end
    b.travel, b.last = travel, from
    b.minutes = (travel + b.work) / 60
    return true
end
-- QuestPlan's Stage 2: a Holiday that starts here ('hub') or let go ('loop') plans afresh at once. `rows` = the steps
-- being planned: a start needs one of the Holiday's among them (else a plan from scratch would not start it either).
function R.HolidayTurn(lock, rows)
    local first = lock and lock.plan and lock.plan.blocks[1]
    local was = first and first.holiday
    if R.holiday and was ~= R.holiday.name then
        for _, row in ipairs(rows or NONE) do if row._holiday == R.holiday.name then return 'hub' end end
        return nil
    end
    -- Over: back to the Return point (ticket 06) when one is saved, else plan afresh.
    if not R.holiday and E.db and type(E.db.holidayReturn) == 'table' then return 'return' end
    if was and not R.holiday then return 'loop' end
    return nil
end
-- QuestPlan's P.Build, as each trip is first routed from where the player stands: a plan that starts a Holiday at a
-- Hub keeps the Return point, the first Petal of that ring's walk from here (the one the player was about to do). Two
-- Holidays back to back keep the first.
function R.SaveReturn(b)
    local start = R.holidayStart
    local part = b.ringParts and b.ringParts[1]
    if not (start and part and b.mapID == start.map and E.db) or E.db.holidayReturn then return end
    R.holidayStart = nil
    E.db.holidayReturn = {map = b.mapID, hub = part.hub, petal = part.petal, dir = b.ringWalk and b.ringWalk.dir}
end
-- P.Build, after the order is set: the ring of the Return point goes first, ahead of everything but a bag trip and the
-- hand-ins that go first (R.HereHandIns). Returns its zone, or nil.
function R.ReturnFirst(blocks)
    local back = R.from and R.from.returning and R.from
    if not back then return end
    for i, b in ipairs(blocks) do
        if b.ring and b.mapID == back.map then
            local at = 1
            while at < i and (blocks[at].bagRun or blocks[at].hereHandIns) do at = at + 1 end
            if i > at then table.insert(blocks, at, table.remove(blocks, i)) end
            return b.mapID
        end
    end
end
-- On the way back, far away on the same continent: "Fly to Orgrimmar" from the known flight path nearest the player,
-- when flying is quicker. Until the player reaches that ring's zone, or the plan no longer starts with that ring.
local function flightName(p)
    return p.npc and P.ZoneName(p) or p.name or 'the flight master'
end
-- The two flight paths to use between `pos` and `to`, when flying is quicker than riding; nil otherwise.
local NO_FLIGHTS = {}     -- TravelSeconds with no flight points: riding only
local function quickerFlight(pos, to, s)
    local a, b = {E.World(pos.mapID, pos.x, pos.y)}, {E.World(to.mapID, to.x, to.y)}
    if not (a[1] and a[1] == b[1]) then return nil end
    local speed = P.RunSpeed(s)
    local by = P.TravelSeconds(pos, to, speed, s.faction)
    local ride = P.TravelSeconds(pos, to, speed, s.faction, NO_FLIGHTS)
    if not (by and ride and by < ride - QUICKER_SECONDS) then return nil end
    local known = P.KnownFlights(s)
    local from, land = P.NearestSpot(a, known), P.NearestSpot(b, known)
    if from and land and from ~= land then return from, land end
end
function R.ReturnFlight(plan, s)
    local back = E.db and E.db.holidayBack
    if type(back) ~= 'table' then return nil end
    local b = plan and plan.blocks and plan.blocks[1]
    local all = rings()
    local h = all and all[back.map] and all[back.map].hubs[back.hub]
    local pos = type(s) == 'table' and s.position
    if not (h and b and b.ringHub and b.mapID == back.map and type(pos) == 'table') or pos.mapID == back.map then
        E.db.holidayBack = nil
        return nil
    end
    local from, land = quickerFlight(pos, R.HubSpot(h, back.map), s)
    if not from then return nil end
    return {id = 'gf-plan:holiday-back-flight', kind = 'information', category = 'Questing', title = 'Fly to ' .. flightName(land),
        body = format('Fly from %s to %s, then go to %s: it\'s quicker than riding. GF takes you back to the ring where you left it.',
            flightName(from), flightName(land), h.name),
        destination = P.Spot(from, 'Flight master'), planFlight = true, questStep = false}
end
-- Refit: a step of the Holiday new to the plan (a hand-in now ready, an objective once picked up) joins its trip in the
-- Leg's order.
function R.PlaceHoliday(blocks, st)
    local b = blocks[1]
    if not (b and b.holiday and st.row._holiday == b.holiday) then return false end
    local at = #b.route + 1
    for i, x in ipairs(b.route) do
        if (x.row._holidayAt or 0) > (st.row._holidayAt or 0) then at = i break end
    end
    table.insert(b.route, at, st)
    b.stops[#b.stops + 1] = st
    if b.quests then b.quests[st.row.quest] = true end
    b.minutes = (b.minutes or 0) + (st.work or 0) / 60
    return true
end
-- The card (GroupedSteps.lua): nil unless the plan just applied starts with the Holiday's trip.
function R.HolidayCard()
    local last = P.last
    local b = last and last.blocks and last.blocks[1]
    if not (b and b.holiday) then return nil end
    -- The progress as of this plan's rows (a refit keeps the trip but not its count).
    local h = R.holiday
    local heading = h and h.name == b.holiday and h.heading or b.holidayHeading
    return {name = b.holiday, heading = heading, quests = b.quests}
end
end

-- ---------------------------------------------------------------- Seeds (zone-rings 28)
-- A Seed is a quest started by an item used from the bags (GLOSSARY.md **Seed**, ADR 0006; owner 2026-12-13). The ring
-- builder classifies every one: a named source (one enemy of any rank, or objects of one kind) outdoors at 25% or more,
-- or with no chance known, is a Stop on the Petal covering it (its quest's pickup in the ring data); below 25% only a
-- hint under that Petal; inside a dungeon a mention on its Dungeon run (ns.RingSeeds, ZoneRings.lua). Anything else
-- (several kinds of enemy, inside another item) is random: planned once the item is in the bags, where "Use <item>"
-- leads at once. A Seed follows the usual level window (Leveling drops it when gray; Completionist keeps it), and once
-- held it is an ordinary quest; one handing in on another ring is a Branch into that ring (R.BandOrder). It never
-- makes a Trip of its own.
do
local LOG_MAX = 20   -- the quest log's size in Classic
-- RingSeeds[q] = {itemID, "source", "npc"/"object", percent or nil, "Dungeon" or nil, "item"}.
local function seedOf(q) local all = ns.RingSeeds return type(all) == 'table' and all[q] or nil end
R.SeedOf = seedOf
-- A quest's title, or "quest <id>" when the data has none.
local function questTitle(q)
    local f = questFacts(q)
    return f and f.title or ('quest ' .. tostring(q))
end
local function itemName(id, fallback)
    local name = E.ItemName and E.ItemName(id)
    if type(name) == 'string' and name ~= '' and not name:find('^item %d') then return name end
    return fallback or name or ('item ' .. tostring(id))
end
local function done(s, q)
    local l = live(s, q)
    return l ~= nil and (l.rewarded == true or l.rewarded == 1) or s.completed ~= nil and s.completed[q] == true
end
-- The prerequisites still to do before a Seed's quest opens (held counts as done: The Ashenvale Hunt in the log opens
-- Shadumbra's Head), in the data's order. Breadcrumbs never gate.
local function gates(q, s)
    local f = questFacts(q)
    local out, any, anyMet = {}, {}, false
    for _, p in ipairs(f and f.prerequisites or NONE) do
        local pre = tonumber(p.pre)
        if pre and pre > 0 and not p.breadcrumb then
            local met = done(s, pre) or inLog(s, pre)
            if p.mode == 'all' then
                if not met then out[#out + 1] = pre end
            else
                any[#any + 1] = pre
                anyMet = anyMet or met
            end
        end
    end
    if any[1] and not anyMet then for _, pre in ipairs(any) do out[#out + 1] = pre end end
    return out
end
-- Whether the character could take a Seed's quest but for its prerequisites: their side, not done, not held, the item
-- not already in the bags (then "Use <item>" covers it). With `level`, also its minimum level. A repeatable one is only
-- ever a hint: the builder keeps repeatables off Stops (Combat Task Briefing I in Silithus).
local function seedFree(q, s, level)
    local f, seed = questFacts(q), seedOf(q)
    if not (f and seed) or done(s, q) or inLog(s, q) or itemCount(seed[1]) > 0 then return false end
    local side = tonumber(f.side) or 0
    if side ~= 0 and side ~= (s.faction == 'Alliance' and 1 or 2) then return false end
    return not level or (tonumber(f.min_level) or 0) <= (tonumber(s.level) or 1)
end
-- A Seed's Stop (or hint) is planned now: free, at its minimum level, its prerequisites done or held, the game's other
-- gates met (class, race, breadcrumbs: Main.lua's Q.Eligible, with held prerequisites counted), and not gray on Leveling.
local function seedOpen(q, s)
    if not seedFree(q, s, true) or gates(q, s)[1] then return false end
    if not completionist() and P.IsGray and P.IsGray(q, s) then return false end
    local planner = ns.ForeverQuestPlanner
    if planner and planner.Eligible then
        -- Held prerequisites count as done: a small overlay on s.completed (Eligible only indexes it), and s itself
        -- when nothing is held.
        local held, state
        for _, p in ipairs(questFacts(q).prerequisites or NONE) do
            local pre = tonumber(p.pre)
            if pre and pre > 0 and inLog(s, pre) then held = held or {}; held[pre] = true end
        end
        if held then
            state = setmetatable({completed = setmetatable(held, {__index = s.completed or NONE})}, {__index = s})
        end
        local ok, yes = pcall(planner.Eligible, q, state or s)
        if ok and yes ~= true then return false end
    end
    return true
end
R.SeedOpen = seedOpen
-- The rings whose Seed Stops the plan carries: the ring of the zone the player stands in (or its host), and the ring
-- of the Petal locked into.
local function seedMaps(s)
    local all, maps = rings(), {}
    if not all then return maps end
    local pos = s.position
    local here = type(pos) == 'table' and R.HostMap(pos.mapID)
    if here and all[here] then maps[#maps + 1] = here end
    local lock = currentLock()
    if lock and lock.map ~= here and all[lock.map] then maps[#maps + 1] = lock.map end
    return maps
end
-- Every Seed Stop of a ring: fn(q, stop, mapID, seed) for each pickup that RingSeeds names (not in a dungeon), at a
-- Stop or as a Hub's own work (a source standing right at the Hub: its spot is the Hub's).
local function eachSeedStop(map, fn)
    local ring = rings()[map]
    for _, h in ipairs(ring and ring.hubs or NONE) do
        for _, w in ipairs(h.work or NONE) do
            local seed = w[2] == 'pickup' and seedOf(w[1])
            if seed and not seed[5] then fn(w[1], h, h.m or map, seed) end
        end
        for _, petal in ipairs(h.petals or NONE) do
            for _, st in ipairs(petal.stops or NONE) do
                for _, w in ipairs(st.work or NONE) do
                    local seed = w[2] == 'pickup' and seedOf(w[1])
                    if seed and not seed[5] then fn(w[1], st, st.m or map, seed) end
                end
            end
        end
    end
end
-- QuestPlan's P.Apply, before Stage 1: each open named Seed on the rings in play becomes a pickup step at its Stop,
-- "Kill Washte Pawne" or "Loot Henrig Lonebrow's Journal". The ring places it (R.Route: the Stop listing its pickup),
-- so it counts toward its Petal and the Petal lock like any quest there.
function R.SeedRows(out, s)
    if type(s) ~= 'table' or type(ns.RingSeeds) ~= 'table' then return end
    local have = {}
    for _, row in ipairs(out) do if type(row) == 'table' and row.id then have[row.id] = true end end
    for _, map in ipairs(seedMaps(s)) do
        eachSeedStop(map, function(q, st, mapID, seed)
            local id = 'fq:' .. q .. ':accept:0'
            if have[id] or not seedOpen(q, s) then return end
            have[id] = true
            local f = questFacts(q)
            local item = itemName(seed[1], seed[6])
            local title = (seed[3] == 'object' and 'Loot ' or 'Kill ') .. seed[2]
            local dest = {mapID = mapID, x = st.x, y = st.y, name = seed[2]}
            dest.zone = P.ZoneName and P.ZoneName(dest) or nil
            out[#out + 1] = {id = id, quest = q, kind = 'accept', title = title, category = 'Questing', destination = dest,
                body = format('%s, then use %s from your bags: it starts %s.', title, item, questTitle(q)),
                zone = dest.zone, level = f and f.level, questStep = true, seedSource = true, seedItem = seed[1],
                source = 'Bundled quest facts'}
        end)
    end
end
-- QuestPlan's P.Apply, before Stage 1: a quest-starter item in the bags (Main.lua's carried-item row) reads "Use <item>
-- (from your bags)" and leads (Q3). While the quest log is full it waits: a line under Later instead of the step.
function R.SeedUse(out, s)
    if type(s) ~= 'table' then return end
    local held = 0
    for _, l in pairs(s.quests or NONE) do if type(l) == 'table' and (l.inLog == true or l.inLog == 1) then held = held + 1 end end
    local most = tonumber(E.Call(C_QuestLog and C_QuestLog.GetMaxNumQuestsCanAccept)) or LOG_MAX
    local waits, n = {}, 0
    for i = 1, #out do
        local row = out[i]
        out[i] = nil
        if type(row) == 'table' and row.kind == 'accept' and row.questStarterItem and type(row.quest) == 'number' then
            local seed = seedOf(row.quest)
            local name = itemName(row.questStarterItem, seed and seed[6])
            if held >= most then
                waits[#waits + 1] = {id = 'gf-plan:seed-waits:' .. row.quest, kind = 'information', category = 'Questing',
                    planAwaiting = true, questStep = false, seedWaits = row.quest,
                    title = format('Use %s once your quest log has room', name),
                    body = format('Your quest log is full (%d of %d). Hand in or abandon a quest, then use %s from your bags: it starts %s.',
                        held, most, name, questTitle(row.quest))}
                row = nil
            else
                row.title = format('Use %s (from your bags)', name)
                row.body = format('Right-click %s in your bags: it starts %s.', name, questTitle(row.quest))
            end
        end
        if row then n = n + 1; out[n] = row end
    end
    for _, w in ipairs(waits) do out[#out + 1] = w end
end
-- The hint under a Petal (Q2): "Hive'Zora Abomination may drop Combat Task Briefing I (2%)." for each low-chance named
-- source there whose quest is open; nil when none. `ring` is a ring's data or its map.
function R.SeedHint(ring, hi, pi, s)
    if type(ring) ~= 'table' then ring = rings() and rings()[ring] end
    local h = ring and hi and ring.hubs and ring.hubs[hi]
    local petal = h and pi and h.petals and h.petals[pi]
    s = s or E.state
    if not (petal and petal.hints and type(s) == 'table') then return nil end
    local lines = {}
    for _, x in ipairs(petal.hints) do
        local seed = seedOf(x[1])
        if seedOpen(x[1], s) then
            lines[#lines + 1] = format('%s may drop %s%s.', x[3], itemName(x[2], seed and seed[6]), x[4] and format(' (%d%%)', x[4]) or '')
        end
    end
    return lines[1] and table.concat(lines, ' ') or nil
end
-- The Dungeon run's mention (Q2, R.InsideLine): "Gnomeregan may drop: Grime-Encrusted Ring (10%)." for each named Seed
-- inside the dungeon the character can take now (level, prerequisites, gray on Leveling: seedOpen); nil when none. Never a fetch step (R.NotFetched).
function R.SeedDrops(name, s)
    s = s or E.state
    if type(name) ~= 'string' or type(s) ~= 'table' or type(ns.RingSeeds) ~= 'table' then return nil end
    local key, list = nameKey(name), {}
    for q, seed in pairs(ns.RingSeeds) do
        if seed[5] and nameKey(seed[5]) == key and seedOpen(q, s) then
            list[#list + 1] = itemName(seed[1], seed[6]) .. (seed[4] and format(' (%d%%)', seed[4]) or '')
        end
    end
    if not list[1] then return nil end
    sort(list)
    return format('%s may drop: %s.', name, table.concat(list, ', '))
end
-- A held Seed handing in on another ring is a Branch into it (Q6): that ring lists its hand-in at a Hub and not its
-- pickup (a named Seed's Stop is on its own ring; a random one has none).
function R.SeedBranch(ring, q)
    local f = questFacts(q)
    local fromItem = false
    for _, st in ipairs(f and f.starts or NONE) do if st.kind == 'item' then fromItem = true end end
    if not fromItem or type(ring) ~= 'table' then return false end
    local handsIn = false
    for _, h in ipairs(ring.hubs or NONE) do
        if has(h.pickup, q) then return false end
        if has(h.turnin, q) then handsIn = true end
        for _, petal in ipairs(h.petals or NONE) do
            for _, st in ipairs(petal.stops or NONE) do if stopHas(st.work, q, 'pickup') then return false end end
        end
    end
    return handsIn
end
-- Completionist (Q5): in the zone the player stands in, one guide row per prerequisite that still gates named Seed
-- sources there: "Shadumbra, Sharptalon and Ursangous drop quests once you have The Ashenvale Hunt", with where it
-- starts. Once it is done (or held) the sources are Stops (R.SeedRows). Leveling has none.
local function giverOf(q)
    local f = questFacts(q)
    local data = ns.ForeverQuestData
    for _, st in ipairs(f and f.starts or NONE) do
        local name = data and data.names and data.names[st.kind .. ':' .. tostring(st.id)]
        if type(name) == 'string' then return name end
    end
end
local function hubOf(q, map)
    local all = rings()
    local function find(ring)
        for _, h in ipairs(ring and ring.hubs or NONE) do if has(h.pickup, q) then return h.name end end
    end
    local found = all and find(all[map])
    if found then return found end
    for _, ring in pairs(all or NONE) do
        found = find(ring)
        if found then return found end
    end
end
function R.SeedGateRows(s)
    if not completionist() or type(s) ~= 'table' or type(s.position) ~= 'table' then return {} end
    local map = R.HostMap(s.position.mapID)
    local all = rings()
    if not (map and all and all[map]) then return {} end
    local byGate, order = {}, {}
    local function add(q, source)
        if not seedFree(q, s) then return end
        for _, pre in ipairs(gates(q, s)) do
            local g = byGate[pre]
            if not g then g = {names = {}, seen = {}}; byGate[pre] = g; order[#order + 1] = pre end
            if not g.seen[source] then g.seen[source], g.names[#g.names + 1] = true, source end
        end
    end
    eachSeedStop(map, function(q, _, _, seed) add(q, seed[2]) end)
    for _, h in ipairs(all[map].hubs or NONE) do
        for _, petal in ipairs(h.petals or NONE) do
            for _, x in ipairs(petal.hints or NONE) do add(x[1], x[3]) end
        end
    end
    local rows = {}
    for _, pre in ipairs(order) do
        local g = byGate[pre]
        sort(g.names)
        local names = #g.names == 1 and g.names[1] or (table.concat(g.names, ', ', 1, #g.names - 1) .. ' and ' .. g.names[#g.names])
        local title = questTitle(pre)
        local giver, hub = giverOf(pre), hubOf(pre, map)
        local where = giver and hub and format('%s, %s', giver, hub) or giver or hub
        rows[#rows + 1] = {id = format('gf-plan:seed-gate:%d:%d', map, pre), kind = 'information', category = 'Questing',
            planAwaiting = true, questStep = false, seedGate = pre,
            title = format('%s %s once you have %s', names, #g.names == 1 and 'drops a quest' or 'drop quests', title),
            body = format('Pick up %s%s first; then GF plans %s as Stops.', title, where and (' (' .. where .. ')') or '',
                #g.names == 1 and 'it' or 'them'),
            destination = P.QuestStartPoint and P.QuestStartPoint(pre) or nil}
    end
    return rows
end
end

-- Fresh Steps on a ring: let go of the order and the place on the ring, so the plan joins at the nearest Hub at once.
local Q = ns.ForeverQuestPlanner
if type(Q) == 'table' and type(Q.Fresh) == 'function' then
    local fresh = Q.Fresh
    Q.Fresh = function(...)
        -- An abandoned chain's Class trip is offered again (ticket 19).
        if E.db then E.db.classTripDropped = nil end
        R.classSeen = {}
        if P.journey and P.journey.ring then
            P.journey, P.locked, P.cache, P.bagRun = nil, nil, nil, nil
            if E.db then E.db.ringPlace = nil end
        end
        return fresh(...)
    end
end
