-- Capital visit (zone-rings 29, owner's grill 2026-12-13; GLOSSARY "Capital visit", ADR 0006 and 0008).
-- A planned stop at a Capital (or a Town that covers everything) for advancement. It is not a Trip. Due only for:
-- new class abilities the money covers, a profession rank whose trainer stands in a Capital, or bags full of things to
-- bank or auction. Hand-ins that end there, recipes to buy, auction selling and the due dungeons' quests given there
-- only ride along. The Capital covering the most reasons wins (a tie: the nearer to the player, by flight path, road
-- and boat; never by the hearth); a Town on the ring under way covering every reason makes a Hub errand instead, a
-- nearer Town off it takes the visit. Held until the
-- Petal under way is finished, unless the player presses "Go now" (Main.lua); a visit under way moves to a place
-- covering the same that is nearer the player (live-audit 29). Once started, the stops lead in walking order
-- from where the player arrives, and the way back returns to the ring. Same rules for both factions, every class,
-- levels 1-60 and both Journeys. Paid-for quests (60860/60870), holiday quests and Writs never come along.
-- Pure planning on QuestPlan's plan; Main.lua gives the hearth (ns.HearthLive) and the "Go now" button.
local _, ns = ...
local P, R, E, D = ns.QuestPlan, ns.RingPlan, ns.Forever, ns.PlanData
if not (P and R and E and D) then return end

local C = {}
ns.CapitalVisit = C
local format, concat, sort, insert, remove = string.format, table.concat, table.sort, table.insert, table.remove
local sqrt, huge = math.sqrt, math.huge
local NONE = {}
local TOWN_YARDS, ARRIVED_YARDS = R.TOWN_YARDS, 150
local HEARTH_SECONDS, CAST_SECONDS, QUICKER_SECONDS = 10, R.CAST_SECONDS, R.QUICKER_SECONDS
local KEEP_SLOTS = 3        -- bags nearly full and at least this many slots of trade goods: worth banking or auctioning
local TRADE_GOODS = 7       -- item class of crafting materials (leather, cloth, ore, herbs...)

-- The six Capitals, with where their bank, auction house, flight master and inn stand (about; on the city's own map).
-- Darnassus has no flight master of its own: flights land at Rut'theran Village (Teldrassil).
local CAPITALS = {
    [1454] = {name = 'Orgrimmar', faction = 'Horde', bank = {49.6, 69.3}, ah = {55.0, 62.2}, flight = {45.1, 63.9}, inn = {54.1, 68.4}},
    [1456] = {name = 'Thunder Bluff', faction = 'Horde', bank = {46.4, 50.5}, ah = {40.4, 51.6}, flight = {47.0, 49.8}, inn = {45.8, 64.7}},
    [1458] = {name = 'Undercity', faction = 'Horde', bank = {66.3, 44.3}, ah = {64.3, 47.8}, flight = {63.3, 48.6}, inn = {67.7, 37.9}},
    [1453] = {name = 'Stormwind City', faction = 'Alliance', bank = {57.1, 72.5}, ah = {53.6, 59.8}, flight = {66.3, 62.1}, inn = {52.6, 65.7}},
    [1455] = {name = 'Ironforge', faction = 'Alliance', bank = {35.6, 60.4}, ah = {24.7, 74.6}, flight = {55.5, 47.8}, inn = {18.1, 51.4}},
    [1457] = {name = 'Darnassus', faction = 'Alliance', bank = {41.4, 43.0}, ah = {56.0, 52.6}, flight = {58.4, 94.0, 1438}, inn = {67.4, 15.6}},
}
C.CAPITALS = CAPITALS
-- Never part of a visit (owner, Q10): the real-money quests.
local NEVER = {[60860] = true, [60870] = true}

local function at(m, p, name) return p and {mapID = p[3] or m, x = p[1], y = p[2], name = name} or nil end
local function yards(a, b)
    local p, q = P.World(a), P.World(b)
    if p and q and p[1] == q[1] then return sqrt((p[2] - q[2]) ^ 2 + (p[3] - q[3]) ^ 2) end
end
local function money(s) return tonumber(s and s.money) or tonumber(E.Call(GetMoney)) or 0 end
local function questFacts(q) local d = ns.ForeverQuestData return d and d.quests and d.quests[q] end

-- A quest no visit ever takes: paid-for, holiday, or a Writ.
function C.Never(q)
    if type(q) ~= 'number' or NEVER[q] then return true end
    local Q = ns.ForeverQuestPlanner
    if Q and Q.seasonalQuests and Q.seasonalQuests[q] then return true end
    local f = questFacts(q)
    return f ~= nil and type(f.title) == 'string' and f.title:find("^Craftsman's Writ") ~= nil
end

-- ---------------------------------------------------------------- places
-- The Capital (map) a spot lies in, or nil (RingPlan's rule: a trainer filed on Mulgore's map may stand in Thunder Bluff).
local function capitalOf(loc) return type(loc) == 'table' and R.CapitalOf(loc) or nil end
C.CapitalOf = capitalOf
-- The Town (a Hub of the player's faction's rings) a spot lies in: {name, ring (map), spot}, or nil.
local townMemo = setmetatable({}, {__mode = 'k'})
local function townOf(loc)
    local all = R.Rings()
    if type(loc) ~= 'table' or not all then return nil end
    local memo = townMemo[loc]
    if memo ~= nil then return memo or nil end
    local best, bestD
    for map, ring in pairs(all) do
        for _, h in ipairs(R.Has(map) and not ring.capital and ring.hubs or NONE) do
            if not h.capital then
                local d = yards(loc, R.HubSpot(h, map))
                if d and d <= TOWN_YARDS and (not bestD or d < bestD) then best, bestD = {name = h.name, ring = map, spot = h._spot}, d end
            end
        end
    end
    townMemo[loc] = best or false
    return best
end
C.TownOf = townOf
local function capitalPlace(m, cap)
    return {key = 'capital:' .. m, kind = 'capital', map = m, name = cap.name, spot = at(m, cap.inn, cap.name)}
end
local function visitTitle(kind, name) return format('%s visit \194\183 %s', kind == 'capital' and 'Capital' or 'Town', tostring(name)) end
-- The place a trainer stands: a Capital of the player's faction, or a Town; key, kind, name, spot.
local function placeOf(site, s)
    local m = capitalOf(site)
    local cap = m and CAPITALS[m]
    if cap then
        if cap.faction ~= s.faction then return nil end
        return capitalPlace(m, cap)
    end
    local t = townOf(site)
    if t then return {key = 'town:' .. t.name, kind = 'town', ring = t.ring, name = t.name, spot = t.spot} end
end

-- ---------------------------------------------------------------- the hearth and class travel
-- {bind = the hearth's place name, ready = the Hearthstone is off cooldown, recall = Astral Recall known and ready}.
function C.Hearth()
    local live = C.Live or ns.HearthLive
    if type(live) ~= 'function' then return NONE end
    local ok, h = pcall(live)
    return ok and type(h) == 'table' and h or NONE
end
-- Where the hearth lands: its Capital's inn, or the Hub of that name.
local function bindSpot(bind)
    if type(bind) ~= 'string' or bind == '' then return nil end
    for m, cap in pairs(CAPITALS) do if cap.name == bind then return at(m, cap.inn, cap.name), m end end
    for map, ring in pairs(R.Rings() or NONE) do
        for _, h in ipairs(R.Has(map) and ring.hubs or NONE) do
            if h.name == bind then return R.HubSpot(h, map) end
        end
    end
end
-- Across the sea: the boat or zeppelin of the quickest crossing (P.TravelSeconds' own choice: same wait and ride for
-- every crossing, so the shortest legs either side), named (owner, Q4; live-audit 23). On one continent: nil.
local KIND_WORD = {ship = 'boat'}   -- what the player calls each kind of transport (tram, ferry, zeppelin as they are)
local function crossing(from, to, name, speed, faction)
    if not (from and to) or yards(from, to) then return nil end
    local best, bestT
    for _, t in ipairs(D.transports or NONE) do
        if t.faction == 'Neutral' or t.faction == faction then
            local a = yards(from, t.from) and P.TravelSeconds(from, t.from, speed, faction)
            local b = yards(t.to, to) and P.TravelSeconds(t.to, to, speed, faction)
            if a and b and (not bestT or a + b < bestT) then best, bestT = t, a + b end
        end
    end
    if not best then return nil end
    local text = format('Take the %s from %s to %s', KIND_WORD[best.kind] or best.kind, best.from.name, best.to.name)
    if best.to.name ~= name then text = text .. format(', then on to %s', name) end
    return text
end
-- The way from `from` to `to` (named `name`): the hearth when it is set there and ready (Astral Recall for a shaman
-- whose Hearthstone is cooling down), else the quickest of a known class teleport (then flight path, boat or road) and
-- the usual way (across the sea, its boat or zeppelin named). GF never suggests setting the hearth (owner, Q4).
-- {seconds, text, by, arrive}.
local function speedOf(s) return P.RunSpeed and P.RunSpeed(s) or 7 end
function C.Way(s, from, to, name)
    local speed = speedOf(s)
    local usual = from and to and P.TravelSeconds(from, to, speed, s.faction) or huge
    local best = {seconds = usual, by = 'travel'}
    local h = C.Hearth()
    local home = bindSpot(h.bind)
    local d = home and yards(home, to)
    local there = d and (d <= TOWN_YARDS or capitalOf(to) and capitalOf(home) == capitalOf(to))
    if there and (h.ready or h.recall) then
        local spell = h.ready and 'your Hearthstone' or 'Astral Recall'
        return {seconds = HEARTH_SECONDS + d / speed, by = 'hearth', arrive = home, text = format('Use %s to %s', spell, h.bind)}
    end
    for _, t in ipairs(R.ClassTravel()) do
        local land = {mapID = t.mapID, x = t.x, y = t.y}
        local via = CAST_SECONDS + (P.TravelSeconds(land, to, speed, s.faction) or huge)
        if via < best.seconds - QUICKER_SECONDS then
            local same = capitalOf(land) and capitalOf(land) == capitalOf(to)
            best = {seconds = via, by = 'teleport', arrive = same and land or nil,
                text = same and format('Use %s', t.name) or format('Use %s, then on to %s', t.name, name)}
        end
    end
    if best.by == 'travel' then best.text = crossing(from, to, name, speed, s.faction) or format('Fly or ride to %s', name) end
    return best
end

-- ---------------------------------------------------------------- the visit under way
-- A visit started by an older GF (before live-audit 23 it could pick Brill over a nearer Thunder Bluff) is chosen
-- again once.
local VISIT_VERSION = 2
local function state()
    if not E.db then return nil end
    local v = E.db.capitalVisit
    if type(v) == 'table' and v.v ~= VISIT_VERSION then
        -- Started on "Go now": the visit chosen again starts at once too (C.Apply).
        E.db.capitalVisit, E.db.capitalVisitGoNow, v = nil, v.goNow or nil, nil
    end
    return type(v) == 'table' and v or nil
end

-- ---------------------------------------------------------------- what makes a visit due
local function abilityList(training, limit) return P.AbilityNames(training.list or NONE, limit) end
local function classTrainers(s)
    local out = {}
    for _, t in ipairs(D.classTrainers and D.classTrainers[tostring(s.class or ''):upper()] or NONE) do
        if not t.faction or t.faction == s.faction then out[#out + 1] = t end
    end
    return out
end
-- New class abilities the money covers (P.CanAffordTraining: at least the cheapest of them).
local function classReason(s)
    local training = P.Training and P.Training(s)
    if not (training and training.list and training.list[1]) or not P.CanAffordTraining(s, training) then return nil end
    local n = #training.list
    local r = {kind = 'class', key = 'class', places = {}, sites = {}, cost = training.cost or 0, training = training,
        text = format('%d new %s %s (%s)', n, tostring(s.class or ''):lower(), n == 1 and 'ability' or 'abilities', ns.QuestValue.Money(training.cost or 0))}
    for _, t in ipairs(classTrainers(s)) do
        local p = placeOf(t, s)
        if p and not r.places[p.key] then r.places[p.key], r.sites[p.key] = p, t end
    end
    return next(r.places) and r or nil
end
-- For TrainingErrands.lua's class-training Hub errand (Main.lua's ns.TrainingLive).
function C.ClassTraining(s)
    local r = type(s) == 'table' and not state() and classReason(s)
    if not r then return nil end
    return {count = #r.training.list, cost = r.cost, affordable = true, text = r.text .. ': ' .. abilityList(r.training, 6) .. '.',
        trainers = classTrainers(s)}
end
-- Profession ranks due whose trainer stands in a Capital (TrainingErrands.lua). One elsewhere only is a Profession trip.
local function professionReasons(s)
    local T = ns.TrainingErrands
    local live = T and T.Current()
    local out = {}
    for _, d in ipairs(live and T.Due(live) or NONE) do
        if d.how == 'trainer' then
            local r = {kind = 'profession', key = 'prof:' .. d.profession .. ':' .. d.newCap, places = {}, sites = {}, due = d,
                text = format('%s %s', d.rank, d.profession)}
            local inCapital = false
            for _, site in ipairs(d.trainers or NONE) do
                local p = site.mapID and placeOf(site, s)
                if p and not r.places[p.key] then
                    r.places[p.key], r.sites[p.key] = p, site
                    if p.kind == 'capital' then inCapital = true end
                end
            end
            if inCapital then out[#out + 1] = r end
        end
    end
    return out
end
-- A due profession rank (T.Due) the visit, or a Trip's stop, takes: its trainer stands in a Capital of the faction.
function C.TakesRank(d, s)
    if type(d) ~= 'table' or d.how ~= 'trainer' or type(s) ~= 'table' then return false end
    for _, site in ipairs(d.trainers or NONE) do
        local p = site.mapID and placeOf(site, s)
        if p and p.kind == 'capital' then return true end
    end
    return false
end
-- Trade goods (leather, cloth, ore, herbs...) filling the bags: slots of them.
local function keepSlots(bags)
    local n = 0
    for id, slots in pairs(bags.slotsOf or NONE) do
        local class = select(6, E.Call(C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant, id))
        if class == TRADE_GOODS then n = n + slots end
    end
    return n
end
-- Bags nearly full of things to bank or put on the auction house: any Capital of the faction.
local function bagReason(s)
    local bags = P.BagState and P.BagState()
    if not (bags and bags.low and keepSlots(bags) >= KEEP_SLOTS) then return nil end
    local r = {kind = 'bags', key = 'bags', places = {}, sites = {}, text = format('bags full (%d free): bank or auction what you keep', bags.free)}
    for m, cap in pairs(CAPITALS) do
        if cap.faction == s.faction then r.places['capital:' .. m] = capitalPlace(m, cap) end
    end
    return r
end
function C.Reasons(s)
    local out = {}
    out[#out + 1] = classReason(s)
    for _, r in ipairs(professionReasons(s)) do out[#out + 1] = r end
    out[#out + 1] = bagReason(s)
    return out
end

-- ---------------------------------------------------------------- choosing where
-- The ring under way: the plan's first trip when it walks a ring.
local function ringNow(plan)
    local b = plan and plan.blocks and plan.blocks[1]
    return b and b.ringData and not b.bagRun and b or nil
end
-- Where the visit would leave from: the Hub of the Petal under way, else where the player stands.
local function leaveFrom(plan, s)
    local b = ringNow(plan)
    return b and b.hub or s.position
end
-- Where the player is now (in flight too), else where the visit would leave from. "Nearer" and the way there are
-- measured from here (live-audit 23: nearly in Thunder Bluff on a flight, the visit was measured from Desolace).
local function fromHere(plan, s)
    return type(s.position) == 'table' and s.position.mapID and s.position or leaveFrom(plan, s)
end
-- A Trip already planned (a Class or Profession trip) that stops where a reason can be done takes it as a stop and
-- clears it (owner, Q8). Returns {reason, block, place, row (the trip's step there)}.
local function onTrip(reason, plan)
    if reason.kind == 'bags' then return nil end
    for _, b in ipairs(plan and plan.blocks or NONE) do
        if b.classTrip or b.professionTrip then
            for _, st in ipairs(b.route or b.stops or NONE) do
                for key, p in pairs(reason.places) do
                    local hit = type(st.loc) == 'table' and (p.kind == 'capital' and capitalOf(st.loc) == p.map
                        or p.kind == 'town' and townOf(st.loc) and townOf(st.loc).name == p.name)
                    if hit then return {reason = reason, block = b, place = p, site = reason.sites[key], row = st.row} end
                end
            end
        end
    end
end
-- Picks the place for the reasons left: {place, covered, later (reasons only another place covers)}, or an errand
-- (every reason doable at a Town on the ring under way), or nil.
local function choose(reasons, s, plan)
    local tally, order = {}, {}
    for _, r in ipairs(reasons) do
        for key, p in pairs(r.places) do
            local t = tally[key]
            if not t then t = {place = p, covered = {}}; tally[key], order[#order + 1] = t, key end
            t.covered[#t.covered + 1] = r
        end
    end
    sort(order)
    local n, ring = #reasons, ringNow(plan)
    local from = fromHere(plan, s)
    local seconds = {}
    -- Nearest from where the player is, by flight path, road, boat and zeppelin: the hearth and class teleports pick no
    -- place (owner, live-audit 23: "If I want to hearth in order to train, I will").
    local speed = speedOf(s)
    local function travel(t)
        if not seconds[t] then seconds[t] = P.TravelSeconds(from, t.place.spot, speed, s.faction) or huge end
        return seconds[t]
    end
    -- A Town on the ring under way that covers every reason: a Hub errand there (owner, Q3).
    for _, key in ipairs(order) do
        local t = tally[key]
        if t.place.kind == 'town' and #t.covered == n and ring and t.place.ring == ring.mapID then return {errand = t.place, covered = t.covered} end
    end
    -- The Capital covering the most reasons; a tie goes to the nearer (live-audit 23: the hearth's Capital no longer).
    local best
    for _, key in ipairs(order) do
        local t = tally[key]
        if t.place.kind == 'capital' then
            if not best or #t.covered > #best.covered or #t.covered == #best.covered and travel(t) < travel(best) then best = t end
        end
    end
    -- A Town off the ring covering every reason and nearer than the Capital takes the visit.
    for _, key in ipairs(order) do
        local t = tally[key]
        if t.place.kind == 'town' and #t.covered == n and (not best or travel(t) < travel(best)) then best = t end
    end
    if not best then return nil end
    local covered, later = {}, {}
    for _, r in ipairs(best.covered) do covered[r] = true end
    for _, r in ipairs(reasons) do if not covered[r] then later[#later + 1] = r end end
    return {place = best.place, covered = best.covered, later = later}
end

-- ---------------------------------------------------------------- the visit's stops
local function stopRow(v, key, title, body, dest, extra)
    local row = {id = format('gf-visit:%d:%s', v.n, key), kind = 'information', category = 'Questing', title = title, body = body,
        destination = dest, capitalVisitStop = true, questStep = false}
    for k, val in pairs(extra or NONE) do row[k] = val end
    return row
end
-- The nearest of a reason's trainers in the chosen place (the trainers of a Capital may stand apart).
local function trainerIn(reason, place, s)
    if reason.kind == 'class' then
        local best, bestD
        for _, t in ipairs(classTrainers(s)) do
            local p = placeOf(t, s)
            if p and p.key == place.key then
                local d = yards(t, place.spot) or huge
                if not bestD or d < bestD then best, bestD = t, d end
            end
        end
        return best
    end
    return reason.sites[place.key]
end
local function reasonRow(v, r, place, s)
    local t = trainerIn(r, place, s)
    if not t then return nil end
    local spot = P.Spot({mapID = t.mapID, x = t.x or 50, y = t.y or 50, name = t.name}, t.name)
    if r.kind == 'class' then
        return stopRow(v, 'class', 'Train at ' .. t.name, format('%s: %s.', r.text, abilityList(r.training, 6)), spot, {visitReason = 'class'})
    end
    local d = r.due
    return stopRow(v, r.key, format('Train %s %s', d.rank, d.profession), format('%s \194\183 %s %d of %d', t.name, d.profession, d.skill, d.cap), spot, {visitReason = r.key})
end
-- Ride-alongs: hand-ins that end in this Capital (ready), and the due dungeons' quests given there (zone-rings 31, Q6).
-- Never a quest of another ring's Capital work, a paid-for or holiday quest, or a Writ.
local function rideAlongs(out, map, s)
    local rows = {}
    for _, row in ipairs(out) do
        local q = type(row) == 'table' and type(row.quest) == 'number' and row.quest
        local dest = q and type(row.destination) == 'table' and row.destination
        if dest and not C.Never(q) and capitalOf(dest) == map then
            local live = s.quests and s.quests[q]
            local ready = type(live) == 'table' and (live.ready == true or live.ready == 1)
            if row.kind == 'turnin' and ready or row.kind == 'accept' and R.Due(q, s) then rows[#rows + 1] = row end
        end
    end
    -- A due dungeon's pickup the list leaves out (an Extra of a ring not under way: live-audit 38) is still taken on
    -- a visit that goes there (owner, 2026-12-16).
    local have = {}
    for _, row in ipairs(rows) do have[row.id or row] = true end
    for _, st in ipairs(P.last and P.last.order or NONE) do
        local row = type(st) == 'table' and st.row
        local q = row and row.kind == 'accept' and type(row.quest) == 'number' and row.quest
        if q and not have[row.id or row] and type(row.destination) == 'table' and capitalOf(row.destination) == map and not C.Never(q)
            and R.Due(q, s) then
            have[row.id or row], rows[#rows + 1] = true, row
        end
    end
    -- Recipes to buy from a vendor in this Capital (QuestPlan keeps every recipe row in P.recipeRows).
    for _, row in ipairs(P.recipeRows or NONE) do
        if type(row.destination) == 'table' and capitalOf(row.destination) == map then rows[#rows + 1] = row end
    end
    return rows
end
-- Walking order from where the player arrives (flight master, inn or teleport spot): nearest first.
local function walking(rows, arrive)
    local out, left, here = {}, {}, arrive
    for _, row in ipairs(rows) do left[#left + 1] = row end
    while left[1] do
        local bi, bd = 1, huge
        for i, row in ipairs(left) do
            local d = here and yards(here, row.destination) or huge
            if d < bd then bi, bd = i, d end
        end
        local row = remove(left, bi)
        out[#out + 1] = row
        here = type(row.destination) == 'table' and row.destination or here
    end
    return out
end

-- ---------------------------------------------------------------- the plan's visit
-- The Petal under way (held, owner Q7): locked into a Petal not yet finished, or with no lock, a ring Petal leading
-- whose objectives are in the log.
-- The Petal lock's name (its ring and Petal), or nil without one.
local function lockName()
    local lock = R.CurrentLock and R.CurrentLock()
    return lock and (tostring(lock.map) .. ':' .. tostring(lock.key)) or nil
end
local function petalUnderWay(plan, out)
    local lock = R.CurrentLock and R.CurrentLock()
    -- After a visit, what is still due waits for the next finished Petal (owner, Q2).
    if lock and E.db.capitalVisitAfter == lockName() then return true end
    if lock then return not lock.done end
    local b = ringNow(plan)
    if not (b and b.ringPetal) then return false end
    for _, row in ipairs(out) do
        if type(row) == 'table' and row.kind == 'objective' and b.quests and b.quests[row.quest] then return true end
    end
    return false
end
-- Where the way back leads: the next Petal's Hub on the ring (or the Band's next ring, or on Completionist the zone
-- being worked: the plan's first trip in each case); after "Go now", the Petal left, at its next step.
local function backTo(plan, goNow)
    local b = plan and plan.blocks and plan.blocks[1]
    if not b then return nil end
    if goNow and b.route and b.route[1] and type(b.route[1].loc) == 'table' then
        local l = b.route[1].loc
        return {mapID = l.mapID, x = l.x, y = l.y, name = b.ringHub or b.zone}
    end
    local spot = b.hub or b.route and b.route[1] and b.route[1].loc
    if type(spot) ~= 'table' then return nil end
    return {mapID = spot.mapID, x = spot.x, y = spot.y, name = b.ringHub or b.zone}
end
-- What a visit would be now: {n, place, covered, later, trips (Q8 stops on planned Trips), errand}, or nil.
function C.Plan(s, plan)
    if type(s) ~= 'table' then return nil end
    local reasons, trips = {}, {}
    for _, r in ipairs(C.Reasons(s)) do
        local t = onTrip(r, plan)
        if t then trips[#trips + 1] = t else reasons[#reasons + 1] = r end
    end
    local v = reasons[1] and choose(reasons, s, plan) or {}
    v.trips = trips
    if not (v.place or v.errand or trips[1]) then return nil end
    return v
end
local function reasonsText(list)
    local parts = {}
    for _, r in ipairs(list) do parts[#parts + 1] = r.text end
    return concat(parts, '; ')
end
-- The visit's stop rows at its place (trainers, bank, auction house, ride-alongs), in walking order.
local function stops(v, s, out, saved)
    local place, rows = v.place, {}
    for _, r in ipairs(v.covered) do rows[#rows + 1] = reasonRow(saved, r, place, s) end
    local cap = place.kind == 'capital' and CAPITALS[place.map]
    local sellFirst
    if cap then
        local bank = saved.bank
        if bank then rows[#rows + 1] = stopRow(saved, 'bank', 'Bank what you keep', 'Put the trade goods you keep in the bank.', at(place.map, cap.bank, 'Bank')) end
        for _, r in ipairs(v.covered) do
            if r.kind == 'class' and (r.cost or 0) > money(s) then sellFirst = true end
        end
        -- Selling rides along whenever trade goods are carried (owner, Q1: hides to sell).
        local bags = P.BagState and P.BagState()
        if bags and not bags.slotsOf and P.ItemSlots then bags.slotsOf = P.ItemSlots() end
        if bank or sellFirst or saved.sell or bags and keepSlots(bags) > 0 then
            saved.sell = true
            rows[#rows + 1] = stopRow(saved, 'ah', 'Sell at the auction house', 'List what you don\'t keep; sell the rest to a vendor.', at(place.map, cap.ah, 'Auction House'), {visitSell = true})
        end
        for _, row in ipairs(rideAlongs(out, place.map, s)) do rows[#rows + 1] = row end
    end
    local kept = {}
    for _, row in ipairs(rows) do if not (row.capitalVisitStop and P.Dismissed(row.id)) then kept[#kept + 1] = row end end
    local ordered = walking(kept, saved.arrive or place.spot)
    -- Selling first when the training costs more than the money carried (owner, Q6).
    if sellFirst then
        for i, row in ipairs(ordered) do
            if row.visitSell then insert(ordered, 1, remove(ordered, i)) break end
        end
    end
    return ordered
end
local function backRow(saved, s)
    local b = saved.back
    if not b then return nil end
    local way = C.Way(s, s.position, b, b.name)
    return stopRow(saved, 'back', 'Back to ' .. tostring(b.name), way.text .. ', then carry on with the ring.',
        P.Spot({mapID = b.mapID, x = b.x, y = b.y, name = b.name}, b.name), {visitBack = true, travel = way.text})
end
-- The Later block's line while the visit is held: "Capital visit · Thunder Bluff" with "Go now" (Main.lua).
local function laterRow(v, s, plan)
    local p = v.place
    local way = C.Way(s, fromHere(plan, s), p.spot, p.name)
    local body = {format('Due: %s.', reasonsText(v.covered))}
    if v.later[1] then body[#body + 1] = format('Due for a later visit: %s.', reasonsText(v.later)) end
    body[#body + 1] = format('Getting there: %s.', way.text)
    body[#body + 1] = 'Starts when this Petal is finished; Go now starts it at once and comes back to this Petal.'
    -- Skipped, it comes back at the next level or for another place.
    return {id = format('gf-visit:due:%s:%s', p.key, tostring(s.level)), kind = 'information', category = 'Questing', planAwaiting = true, questStep = false, capitalVisitDue = true,
        title = visitTitle(p.kind, p.name), body = concat(body, ' '), travel = way.text,
        destination = P.Spot(p.spot, p.name)}
end
-- Where the player arrives: the hearth's inn or the teleport's spot, else the Capital's flight master.
local function arrival(way, p)
    local a = way.arrive or p.kind == 'capital' and at(p.map, CAPITALS[p.map].flight) or p.spot
    return a and {mapID = a.mapID, x = a.x, y = a.y} or nil
end
-- No trip planned to go back to: back where the visit left from (its Hub, else that zone).
local function here(spot)
    if type(spot) ~= 'table' or not spot.mapID then return nil end
    return {mapID = spot.mapID, x = spot.x, y = spot.y, name = R.HubAt(spot) or P.ZoneName(spot)}
end
-- Keeps the visit's place, and the way there, in what is saved.
local function placeTo(saved, p, way)
    saved.key, saved.kind, saved.map, saved.name, saved.ring = p.key, p.kind, p.map, p.name, p.ring
    saved.spot, saved.how, saved.arrive = {mapID = p.spot.mapID, x = p.spot.x, y = p.spot.y}, way.text, arrival(way, p)
    return saved
end
-- Starts the visit: kept in the character's settings until its stops and the way back are done.
local function start(v, s, plan, goNow)
    E.db.capitalVisitN = (tonumber(E.db.capitalVisitN) or 0) + 1
    local p = v.place
    local way = C.Way(s, fromHere(plan, s), p.spot, p.name)
    local bags = false
    for _, r in ipairs(v.covered) do if r.kind == 'bags' then bags = true end end
    local saved = placeTo({v = VISIT_VERSION, n = E.db.capitalVisitN, goNow = goNow or nil, bank = bags or nil,
        back = backTo(plan, goNow) or here(leaveFrom(plan, s))}, p, way)
    E.db.capitalVisit = saved
    return saved
end
-- The player stands in the visit's place: inside its Capital, or within a Town's reach.
local function inPlace(pos, saved)
    if type(pos) ~= 'table' then return false end
    if saved.kind == 'capital' then return capitalOf(pos) == saved.map end
    local d = saved.spot and yards(pos, saved.spot)
    return d ~= nil and d <= TOWN_YARDS
end
-- The visit's place again from what was kept, and the reasons that place still covers.
local function resume(saved, s)
    local place = {key = saved.key, kind = saved.kind, map = saved.map, name = saved.name, ring = saved.ring, spot = saved.spot}
    local covered = {}
    for _, r in ipairs(C.Reasons(s)) do if r.places[saved.key] then covered[#covered + 1] = r end end
    return {place = place, covered = covered, later = {}}
end
-- The visit under way moves to a nearer place covering everything it is still for (live-audit 29: on the Elder Rise
-- beside Thunder Bluff's druid trainers, the visit started from Desolace still sent the druid to Bloodhoof Village).
-- Nearer is measured from where the player stands (owner, live-audit 23), by flight path, road, boat and zeppelin, and
-- must beat the place kept by QUICKER_SECONDS so the visit never flips between two places about as near. Its number,
-- "Go now" and the way back are kept. Never once the player is in the kept place. Covered: the reasons the kept place
-- still covers (resume). True when the visit moved.
local function moveNearer(saved, s, plan, covered)
    local pos = s.position
    if type(pos) ~= 'table' or not pos.mapID or inPlace(pos, saved) or not saved.spot or not covered[1] then return false end
    local speed, from, ring = speedOf(s), fromHere(plan, s), ringNow(plan)
    local kept = P.TravelSeconds(from, saved.spot, speed, s.faction) or huge
    local best, bestT
    for key, p in pairs(covered[1].places) do
        -- A Town on the ring under way is a Hub errand, never a visit (owner, Q3).
        local all = key ~= saved.key and not (p.kind == 'town' and ring and p.ring == ring.mapID)
        for i = 2, #covered do all = all and covered[i].places[key] ~= nil end
        if all then
            local t = P.TravelSeconds(from, p.spot, speed, s.faction) or huge
            if t + QUICKER_SECONDS < kept and (not bestT or t < bestT or t == bestT and key < best.key) then best, bestT = p, t end
        end
    end
    if not best then return false end
    placeTo(saved, best, C.Way(s, from, best.spot, best.name))
    return true
end
-- "Go now" (Main.lua): the held visit starts at once; the Petal lock stays as it is.
function C.GoNow()
    local s, plan = E.state, P.last
    local v = type(s) == 'table' and C.Plan(s, plan)
    if not (v and v.place) or state() then return false end
    start(v, s, plan, true)
    P.cache = nil
    return true
end
-- Rows for a trip stop (Q8): "Train at <trainer>" right after the Trip's step in that town.
local function tripRows(out, v, s)
    for _, t in ipairs(v.trips or NONE) do
        local trainer = trainerIn(t.reason, t.place, s)
        local after
        for k, row in ipairs(out) do if row == t.row then after = k break end end
        if trainer and after then
            local saved = {n = 0}
            local row = reasonRow(saved, t.reason, t.place, s)
            if row and not P.Dismissed(row.id) then
                row.id, row.tripStop = format('gf-visit:trip:%s:%s', t.reason.key, tostring(s.level)), true
                insert(out, after + 1, row)
            end
        end
    end
end
-- The Hub errand (Q3): every due reason doable at a Town on the ring under way. TrainingErrands' own rows for that Town
-- (same ids, Skip and Done as when standing there: Main.lua's R.WithTraining), planned in advance as steps of the ring
-- right after its first steps in that Town. Rows already there (the player in the Town) or skipped there are left out.
local ERRAND_KINDS = {class = true, rank = true}
local function errandRows(out, v, s)
    local T, place = ns.TrainingErrands, v.errand
    local live = T and T.Current()
    if not (live and place.spot) then return end
    if live.classTraining == nil then live.classTraining = C.ClassTraining(s) end
    local town = {key = place.name .. ':' .. tostring(place.spot.mapID), name = place.name, mapID = place.spot.mapID,
        near = function(site) local d = yards(site, place.spot) return d ~= nil and d <= TOWN_YARDS end}
    local present, after, firstHeld = {}, nil, nil
    for k, row in ipairs(out) do
        present[row.id or row] = true
        local spot = type(row.destination) == 'table' and townOf(row.destination)
        if spot and spot.name == place.name and (not after or after == k - 1) then after = k end
        if row.planAwaiting and not firstHeld then firstHeld = k end
    end
    -- No step in that Town: standing in it, the errand is done now, first (a loop seldom starts there: live-audit 38).
    local pos = s.position
    if not after and type(pos) == 'table' and town.near(pos) then after = 0 end
    after = after or (firstHeld and firstHeld - 1) or #out
    local skips = ns.TrainSkips or NONE
    for _, row in ipairs(T.Rows(live, town)) do
        if ERRAND_KINDS[row.trainErrand] and not present[row.id] and not P.Dismissed(row.id) and skips[row.profession] ~= town.key then
            after = after + 1
            insert(out, after, row)
        end
    end
end
-- QuestPlan's P.Apply, once the plan is applied: the visit's rows. Held: one line under Later (returned rows go
-- there). Leading: its stops, then the way back, on top (returns their count so the step list heads them "Now").
-- Returns lead (number of rows leading), later (a row for under Later) and the visit's name.
function C.Apply(out, s, plan)
    if type(out) ~= 'table' or type(s) ~= 'table' or not E.db then return 0 end
    local saved = state()
    if saved then
        local v = resume(saved, s)
        if moveNearer(saved, s, plan, v.covered) then v = resume(saved, s) end
        local rows = stops(v, s, out, saved)
        local back = backRow(saved, s)
        local arrived = saved.back and yards(s.position, saved.back) and yards(s.position, saved.back) <= ARRIVED_YARDS
        if not rows[1] and (not back or P.Dismissed(back.id) or arrived) then
            E.db.capitalVisit, E.db.capitalVisitAfter = nil, lockName()
        else
            -- The way there from where the player stands, for the arrow line when the place lies on another continent
            -- (Main.lua N.Tick, live-audit 23); none once there. The way back carries its own.
            local there = type(s.position) == 'table' and not inPlace(s.position, saved) and C.Way(s, s.position, saved.spot, saved.name) or nil
            for _, row in ipairs(rows) do row.travel = there and there.text or nil end
            if back and not P.Dismissed(back.id) then rows[#rows + 1] = back end
            local taken = {}
            for _, row in ipairs(rows) do taken[row] = true end
            local kept = {}
            for _, row in ipairs(out) do if not taken[row] then kept[#kept + 1] = row end end
            for i = 1, #out do out[i] = nil end
            for i, row in ipairs(rows) do out[i] = row end
            for _, row in ipairs(kept) do out[#out + 1] = row end
            if rows[1] then
                -- First line the due reasons (owner, Q6), then the stop itself; the way there under it.
                local first = rows[1]
                local body = tostring(first.body or ''):gsub('^Due: [^\n]*\n?', '')
                if #v.covered > 0 then first.body = format('Due: %s.', reasonsText(v.covered)) .. (body ~= '' and '\n' .. body or '') end
                first.recommendationReason = format('Plan: %s visit to %s. Getting there: %s.',
                    saved.kind == 'capital' and 'Capital' or 'Town', tostring(saved.name), tostring(there and there.text or saved.how))
            end
            return #rows, nil, visitTitle(saved.kind, saved.name)
        end
    end
    local v = C.Plan(s, plan)
    if not (v and v.place) then E.db.capitalVisitGoNow = nil end
    if not v then return 0 end
    tripRows(out, v, s)
    if v.errand then errandRows(out, v, s) end
    if not v.place then return 0 end
    local goNow = E.db.capitalVisitGoNow
    if not goNow and petalUnderWay(plan, out) then return 0, laterRow(v, s, plan) end
    E.db.capitalVisitGoNow = nil
    start(v, s, plan, goNow)
    return C.Apply(out, s, plan)
end
