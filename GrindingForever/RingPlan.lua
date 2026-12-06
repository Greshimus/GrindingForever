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

local function rings() return type(ns.ZoneRings) == 'table' and ns.ZoneRings or nil end
function R.Has(mapID)
    local all = rings()
    local ring = all and mapID and all[mapID]
    return type(ring) == 'table' and type(ring.hubs) == 'table' and ring.hubs[1] ~= nil
end
-- A quest on a ring's Waiting list (above its Band, no level or no place): never a Stop on that ring (ticket 09).
function R.Waits(mapID, q)
    local all = rings()
    local ring = all and mapID and all[mapID]
    if type(ring) ~= 'table' or type(ring.waiting) ~= 'table' or not q then return false end
    if not ring._waits then
        ring._waits = {}
        for _, w in ipairs(ring.waiting) do if type(w) == 'table' and w[1] then ring._waits[w[1]] = true end end
    end
    return ring._waits[q] == true
end
-- The Completionist journey on a ring (ticket 09): GF's planner walks the ring of the zone the player stands in (gray
-- quests kept, the ring left only when its quests are done); elsewhere Completionist keeps its world-wide order.
function R.Completionist(s)
    s = s or E.state
    local pos = type(s) == 'table' and s.position
    return E.db ~= nil and E.db.journey == 'Completionist' and not E.db.questPlanOff and type(pos) == 'table' and R.Has(pos.mapID)
end
local function yards(a, b)
    local p, q = P.World(a), P.World(b)
    if p and q and p[1] == q[1] then return math.sqrt((p[2] - q[2]) ^ 2 + (p[3] - q[3]) ^ 2) end
end
local function spot(mapID, x, y, name) return {mapID = mapID, x = x, y = y, name = name} end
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
        h._spot = h._spot or spot(mapID, h.x, h.y, h.name)
        list[#list + 1] = {hub = hi, loc = h._spot}
        for pi, petal in ipairs(h.petals or {}) do
            for si, st in ipairs(petal.stops or {}) do
                st._spot = st._spot or spot(mapID, st.x, st.y)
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
            match = action == 'pickup' and has(h.pickup, q) or action == 'turnin' and has(h.turnin, q) or not action and stopHas(h.work, q)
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

-- Each ring block becomes one trip per Petal (in ring order, back to back), so the step list's "Now" is the current
-- Petal, its last step the return to the Hub, and the plan's order holds Petal by Petal.
function R.Explode(blocks)
    local out = {}
    for _, b in ipairs(blocks) do
        if b.ringParts and b.route and #b.route > 0 then
            local marker = {}
            for _, part in ipairs(b.ringParts) do
                local h = b.ringData.hubs[part.hub]
                local nb = {mapID = b.mapID, zone = b.ringName, stops = {}, work = 0, value = 0, quests = {}, xp = 0, gold = 0,
                    upgrades = {}, route = part.route, hub = h._spot, last = h._spot, ringHub = h.name, ringPetal = part.petal,
                    siblingOf = marker, returns = {}, ringHubIndex = part.hub, ringData = b.ringData, ringWalk = b.ringWalk,
                    ringName = b.ringName, ringRank = rank(b.ringData, b.ringWalk, part.hub, part.petal)}
                local returns = 0
                for _, st in ipairs(part.route) do
                    local q = st.row.quest
                    nb.stops[#nb.stops + 1] = st
                    nb.work = nb.work + (st.work or 0)
                    if not nb.quests[q] then
                        nb.quests[q] = true
                        local qv = st.quest or {}
                        nb.value, nb.xp, nb.gold = nb.value + (qv.value or 0), nb.xp + (qv.xp or 0), nb.gold + (qv.gold or 0)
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
    return {key = format('%d:%s:%s', b.mapID, b.ringHub, tostring(b.ringPetal or 0)), name = b.zone, hub = b.ringHub,
        anchor = b.hub, quests = b.quests, places = places, petal = name,
        flight = R.FlightLine(b.hub, format('%d:%s', b.mapID, b.ringHub))}
end

-- ---------------------------------------------------------------- the Hub rules (ticket 05)
-- The Hub of the ring the player stands in, or nil.
function R.HubAt(pos)
    local all = rings()
    local ring = all and type(pos) == 'table' and pos.mapID and all[pos.mapID]
    if not (ring and R.Has(pos.mapID)) then return nil end
    for _, h in ipairs(ring.hubs) do
        local d = yards(pos, spot(pos.mapID, h.x, h.y))
        if d and d <= HUB_YARDS then return h.name end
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
    -- Whether the ring was already mostly gray when planned (ticket 07): then only a new leave condition moves on.
    local present = {}
    for _, row in ipairs(rows) do if type(row.quest) == 'number' then present[row.quest] = true end end
    local gray = plan.refitted and old and old.gray
    if gray == nil then gray = R.MostlyGray(b.mapID, present) end
    -- The due Critical quests already weighed (ticket 08); a refit keeps the plan's own set.
    local due = plan.refitted and old and old.due or not plan.refitted and R.DueSet(rows, s) or {}
    return {hub = (not plan.refitted or old and old.hub == here) and here or nil, key = key(rows), gray = gray, due = due}
end
-- Stage 2's decision on a ring (QuestPlan.lua, S2.decision): nil when the order held is not a ring's, 'dungeon' after a
-- dungeon run, 'hub' to plan afresh in a Hub (back with the Petal done or sent home; or, still in the Hub the plan was
-- made in, quests handed in or picked up there), else false (the order holds: nothing else moves it).
function R.Decide(lock, rows, s)
    local first = lock and lock.plan and lock.plan.blocks[1]
    if not (first and first.ringHub) then return nil end
    if (P.clears or 0) ~= lock.clears then return 'dungeon' end
    local leave = R.Leave(lock, rows)
    if leave then return leave end
    local r = lock.ring or {}
    lock.ring = r
    if R.Home(s, first) then r.home = true end
    local hub = R.HubAt(s and s.position)
    if not hub or s.position.mapID ~= first.mapID then return false end
    -- A Critical quest elsewhere came due: leave the ring here (ticket 08).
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
    return journey ~= nil and journey.ring ~= nil and type(s) == 'table' and type(s.position) == 'table' and s.position.mapID == journey.ring
end
-- Before a plan from scratch: where on the ring to start (R.Route reads R.from). A new session in the ring's zone
-- resumes the Petal under way; any other plan from scratch, except at a Hub, rejoins at the nearest Stop going the
-- same way round.
function R.Prepare(why, s)
    R.from = nil
    local saved = E.db and E.db.ringPlace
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
    local b = plan and plan.blocks and plan.blocks[1]
    if not (b and b.ringHub and b.ringWalk) then return end
    if E.db then E.db.ringPlace = {map = b.mapID, hub = b.ringHubIndex, petal = b.ringPetal, dir = b.ringWalk.dir} end
    if P.journey then P.journey.ring = b.mapID end
end
-- Stage 2's refit on a ring: a step new to the plan (a quest picked up, a hand-in now ready) joins the Petal and Stop
-- where its work is, in the Petal's order; the steps already listed keep their places. A hand-in at the Hub of the
-- Petal under way waits at its end (back at the Hub). Returns false when the step is not on a ring of the plan.
function R.Place(blocks, st)
    local loc = st.loc
    if R.PlaceBridge(blocks, st, E.state) then return true end
    if R.Waits(loc.mapID, st.row.quest) then return false end
    local model
    for _, b in ipairs(blocks) do if b.ringData and b.mapID == loc.mapID then model = b break end end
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
        target = {mapID = model.mapID, zone = model.zone, stops = {}, work = 0, value = 0, quests = {}, xp = 0, gold = 0, upgrades = {},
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
-- Every quest a ring holds (picked up, handed in or worked at its Hubs and Stops), not its Waiting list.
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
    for q in pairs(set) do if R.Waits(mapID, q) then set[q] = nil end end
    ring._quests = set
    return set
end
-- The ring's quests have mostly gone gray: of the player's quests on the ring, more than half left the steps as
-- outleveled (P.left; the kept gray quests, Critical or worth it for their chain, are not among them). `present` =
-- the quests still planned (a set). Completionist drops nothing as gray, so its ring never goes gray.
function R.MostlyGray(mapID, present)
    local set = questSet(mapID)
    if not set then return false end
    local gray, left = 0, 0
    for q in pairs(present or {}) do if set[q] then left = left + 1 end end
    for _, e in ipairs(P.left or {}) do if e.why == 'outleveled' and set[e.quest] and not (present and present[e.quest]) then gray = gray + 1 end end
    return gray > left
end
-- The leave conditions, before the Hub rules (R.Decide): 'loop' when none of the player's steps is on the ring any
-- more (its quests done or dropped), 'gray' when a level-up has just turned most of its quests gray (mid-Petal too).
function R.Leave(lock, rows)
    local first = lock.plan.blocks[1]
    local onRing, present = {}, {}
    for _, b in ipairs(lock.plan.blocks) do
        if b.ringData == first.ringData then for q in pairs(b.quests or {}) do onRing[q] = true end end
    end
    local any = false
    for _, row in ipairs(rows) do
        if type(row.quest) == 'number' then
            present[row.quest] = true
            if onRing[row.quest] then any = true end
        end
    end
    if not any then return 'loop' end
    if not (lock.ring and lock.ring.gray) and R.MostlyGray(first.mapID, present) then return 'gray' end
end
-- ---------------------------------------------------------------- walking a bridge (ticket 15)
-- The Bridge rings a character can use: its level's bridge and the ones below it (their quests that aren't gray are
-- still worth doing; gray ones leave the steps as usual), never a higher one (those quests wait). A Hub shared by two
-- bridges is one Hub, named by the higher bridge. index[q] = the Hub where quest q is picked up.
local TOWN_YARDS = 250
local bridgeMemo = {}
local function bridgeHubs(s)
    local level, faction = type(s) == 'table' and tonumber(s.level), type(s) == 'table' and s.faction
    if not (level and faction) or type(ns.BridgeRings) ~= 'table' then return nil end
    local memoKey = faction .. ':' .. level
    local memo = bridgeMemo[memoKey]
    if memo and memo.data == ns.BridgeRings then return memo end
    local usable = {}
    for _, br in ipairs(ns.BridgeRings) do
        if br.faction == faction and type(br.band) == 'table' and br.band[1] <= level then usable[#usable + 1] = br end
    end
    sort(usable, function(a, b) return a.band[1] > b.band[1] end)
    local list, byKey, index = {}, {}, {}
    for _, br in ipairs(usable) do
        local label = format('Bridge %d-%d', br.band[1], br.band[2])
        for _, leg in ipairs(br.legs or {}) do
            for _, h in ipairs(leg.hubs or {}) do
                if h.mapID and h.x and h.y then
                    local k = h.mapID .. ':' .. tostring(h.name)
                    local hub = byKey[k]
                    if not hub then
                        hub = {key = k, name = h.name, mapID = h.mapID, capital = h.kind == 'capital', label = label,
                            trip = format('%s (%s)', label, tostring(h.name)), spot = spot(h.mapID, h.x, h.y, h.name)}
                        byKey[k], list[#list + 1] = hub, hub
                    end
                    for _, q in ipairs(h.pickup or {}) do index[q] = index[q] or hub end
                end
            end
        end
    end
    memo = {data = ns.BridgeRings, list = list, index = index, zones = {}}
    bridgeMemo[memoKey] = memo
    return memo
end
-- In a bridge Hub's town: anywhere in a capital (its stops are NPCs, no terrain), else within TOWN_YARDS of the Hub.
local function inTown(hub, loc)
    if type(loc) ~= 'table' then return false end
    if hub.capital then return loc.mapID == hub.mapID end
    local d = yards(hub.spot, loc)
    return d ~= nil and d <= TOWN_YARDS
end
local function nearestBridgeHub(list, loc)
    local best, bestD
    for _, hub in ipairs(list) do
        local d = hub.capital and loc.mapID == hub.mapID and 0 or yards(hub.spot, loc)
        if d and (not bestD or d < bestD) then best, bestD = hub, d end
    end
    return best
end
-- A quest on a Bridge ring the character can use.
function R.OnBridge(q, s)
    local b = bridgeHubs(s)
    return b ~= nil and b.index[q] ~= nil
end
-- The bridge Hub a step belongs to, or nil (then it is planned as before: its zone's ring, or the old loops for a
-- waiting quest whose bridge Hub isn't built yet). A bridge quest's pickup goes to the Hub that gives it, its other
-- steps to a bridge Hub when they are in its town; elsewhere they are a bridge trip in their own zone (no spot: the
-- trip is named by QuestPlan, "Bridge 30-39 (Stranglethorn Vale)"). Another zone's quest handed in at a bridge Hub on
-- a Zone ring (1839, from the Barrens, handed in at Sen'jin) is a bridge step too, never a Stop on that ring.
function R.BridgeHub(row, loc, s)
    local b = bridgeHubs(s)
    local q = type(row) == 'table' and row.quest
    if not (b and q and type(loc) == 'table') then return nil end
    local own = b.index[q]
    if own then
        if row.kind == 'accept' then return own end
        local hub = nearestBridgeHub(b.list, loc)
        if hub and inTown(hub, loc) then return hub end
        local key = format('zone:%s:%s', tostring(loc.mapID), own.label)
        b.zones[key] = b.zones[key] or {key = key, label = own.label, mapID = loc.mapID}
        return b.zones[key]
    end
    if row.kind == 'turnin' and R.Has(loc.mapID) and not questSet(loc.mapID)[q] then
        for _, hub in ipairs(b.list) do if not hub.capital and inTown(hub, loc) then return hub end end
    end
end
-- Bridge quests in a town a trip already passes through go on that trip (QuestPlan's P.Build, before routing): the
-- town's pickups and hand-ins, never objectives. A trip passes through a town when it has a step there. A Zone ring's
-- trips never take them: a waiting quest is never on its zone's ring (ticket 09), and step 2 of a chain on a bridge is
-- never pulled onto the ring where step 1 finished. `make` and `add` build blocks.
local function passes(o, hub)
    if o.bridge or o.bagRun or o.ring then return false end
    for _, st in ipairs(o.stops) do if inTown(hub, st.loc) then return true end end
    return false
end
function R.Bundle(blocks, make, add)
    local out = {}
    for _, b in ipairs(blocks) do
        local hub, into = b.bridge and b.bridgeHub and b.bridgeHub.spot and b.bridgeHub, nil
        if hub then for _, o in ipairs(blocks) do if not into and passes(o, hub) then into = o end end end
        if into then
            local rest = make(b.mapID, b.zone)
            rest.bridge, rest.waits, rest.bridgeHub, rest.bridgeName, rest.hubHint = true, true, hub, b.bridgeName, b.hubHint
            for _, st in ipairs(b.stops) do
                if st.row.kind == 'objective' or not inTown(hub, st.loc) or not add(into, st) then add(rest, st) end
            end
            if rest.stops[1] then out[#out + 1] = rest end
        else
            out[#out + 1] = b
        end
    end
    return out
end
-- Where next (QuestPlan's P.Build, after its trips are scored): the usable bridges are scored like a zone, their trips
-- together (value per minute over all of them). When they beat the best trip (by the keep margin when that trip is the
-- one under way), or one of their trips already does, the bridge's trips go first; they always run back to back.
function R.Weigh(blocks, s, keep, committed)
    local value, minutes, list, top = 0, 0, {}, nil
    for _, b in ipairs(blocks) do
        if b.bridge then
            list[#list + 1] = b
            value, minutes = value + (b.value or 0), minutes + (b.minutes or 0)
        elseif not top then top = b end
    end
    if not list[1] then return end
    local marker = {}
    for _, b in ipairs(list) do b.siblingOf = marker end
    local score = value / math.max(1, minutes)
    if top and not blocks[1].bridge and score <= top.score * (top.mapID == committed and keep or 1) then return end
    sort(list, function(a, b) return (a.score or 0) > (b.score or 0) end)
    local kept = {}
    for _, b in ipairs(blocks) do if not b.bridge then kept[#kept + 1] = b end end
    for i, b in ipairs(list) do blocks[i] = b end
    for i, b in ipairs(kept) do blocks[#list + i] = b end
end
-- Walking the bridge (QuestPlan's P.Build, once the trips are in order): its trips go Hub to Hub, each time to the
-- Hub soonest reached on this continent (by a known flight path when that's quicker, else walking or riding), the
-- other continent's Hubs after, and end at a Hub shared
-- with the Zone ring that comes next, so the player steps onto that ring there. Each trip says how its leg is made.
-- Returns true when the order changed (the trips are then routed again).
local NO_FLIGHTS = {}
function R.WalkBridge(blocks, start, speed, faction)
    local i0
    for i, b in ipairs(blocks) do if b.bridge and b.bridgeHub then i0 = i break end end
    if not i0 then return false end
    local run, i1 = {}, i0
    while blocks[i1] and blocks[i1].bridge and blocks[i1].bridgeHub and blocks[i1].siblingOf == blocks[i0].siblingOf do
        run[#run + 1], i1 = blocks[i1], i1 + 1
    end
    local from0 = i0 > 1 and blocks[i0 - 1].last or start
    local function anchor(b) return b.bridgeHub.spot or b.last or b.stops[1] and b.stops[1].loc end
    local order, from = {}, from0
    while #run > 0 do
        -- This continent's Hubs first; the sea is crossed once they are done.
        local bestI, bestT, bestHere
        for i, b in ipairs(run) do
            local here = not from or yards(from, anchor(b)) ~= nil
            local t = from and P.TravelSeconds(from, anchor(b), speed, faction) or 0
            if t and (not bestT or here and not bestHere or here == bestHere and t < bestT) then bestI, bestT, bestHere = i, t, here end
        end
        local b = table.remove(run, bestI or 1)
        order[#order + 1], from = b, anchor(b)
    end
    -- The Zone ring next: end the walk at a Hub it shares (unless that Hub's trip is the one under way).
    local nextUp = blocks[i1]
    local ring = nextUp and (nextUp.ring or nextUp.ringData) and rings()[nextUp.mapID]
    if ring and #order > 1 then
        for k = #order, 1, -1 do
            local shared = false
            for _, h in ipairs(ring.hubs) do
                if order[k].bridgeHub.spot and inTown(order[k].bridgeHub, spot(nextUp.mapID, h.x, h.y)) then shared = true end
            end
            if shared and not (k == 1 and i0 == 1) then
                table.insert(order, table.remove(order, k))
                break
            end
        end
    end
    local changed = false
    from = from0
    for k, b in ipairs(order) do
        if blocks[i0 + k - 1] ~= b then changed = true end
        blocks[i0 + k - 1] = b
        local to, name = anchor(b), b.bridgeHub.name
        b.legBy, b.legLine = nil, nil
        if from and to and b.bridgeHub.spot and not inTown(b.bridgeHub, from) then
            local by = P.TravelSeconds(from, to, speed, faction)
            local walk = P.TravelSeconds(from, to, speed, faction, NO_FLIGHTS)
            if not yards(from, to) then b.legBy = 'sea'
            elseif by and walk and by < walk - 1 then b.legBy = 'fly'
            else b.legBy = 'walk' end
            b.legLine = b.legBy == 'fly' and format('Fly to %s: you have the flight path, and it\'s quicker.', name)
                or b.legBy == 'walk' and format('Walk or ride to %s.', name)
                or format('Take the boat or zeppelin toward %s.', name)
        end
        from = to
    end
    return changed
end

-- Stage 2's refit (R.Place): a bridge step new to the plan joins its Hub's bridge trip, else a new bridge trip after
-- the others, never a Zone ring (step 2 of a chain, on a bridge, isn't pulled onto the ring where step 1 finished).
function R.PlaceBridge(blocks, st, s)
    local hub = R.BridgeHub(st.row, st.loc, s)
    if not hub then return false end
    local target, lastAt, marker
    for bi, b in ipairs(blocks) do
        if b.bridge then
            lastAt, marker = bi, marker or b.siblingOf
            if not target and b.bridgeHub and b.bridgeHub.key == hub.key then target = b end
        end
    end
    if not target then
        target = {mapID = hub.mapID, zone = hub.trip, stops = {}, work = 0, value = 0, quests = {}, xp = 0, gold = 0, upgrades = {},
            route = {}, minutes = 0, bridge = true, waits = true, bridgeHub = hub, bridgeName = hub.label, siblingOf = marker or {},
            hubHint = not hub.capital and hub.spot or nil, last = st.loc}
        table.insert(blocks, lastAt and lastAt + 1 or #blocks + 1, target)
    end
    target.route[#target.route + 1], target.stops[#target.stops + 1] = st, st
    target.quests[st.row.quest] = true
    target.minutes = (target.minutes or 0) + (st.work or 0) / 60
    return true
end

-- ---------------------------------------------------------------- Critical quests off the ring (ticket 08)
-- A Critical quest (a dungeon breadcrumb or a step of a dungeon's quest series, QuestPlan's P.Critical) is due once
-- the character is within about DUE_LEVELS of its dungeon's lowest level (and hasn't outleveled it). On the ring under
-- way it just keeps its Stop (never dropped as gray). Elsewhere it is a reason to leave that ring at the next Hub: a
-- trip of its own goes first, taking along the other errands in the same town (other quests' steps, a bridge's pickups
-- and hand-ins, a class training line when the trainer is there). Further from its dungeon it waits, like any quest,
-- for a trip that goes there. Completionist stays on its ring (ticket 09). Steps inside the dungeon: ticket 16.
local DUE_LEVELS = 3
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
-- The class trainer in that town, when there is training to do: "Plan: train at Grezz Ragefist while you're in
-- Orgrimmar (8 new abilities)."
local function trainLine(s, spots, zone)
    local D = ns.PlanData
    local list = D and D.classTrainers and D.classTrainers[tostring(s.class or ''):upper()]
    local training = list and P.Training and P.Training(s)
    if not (training and (#(training.list or {}) > 0 or training.guess)) then return nil end
    -- Same rule as the training step: never while the money covers none of the abilities (QuestPlan P.CanAffordTraining).
    if P.CanAffordTraining and not P.CanAffordTraining(s, training) then return nil end
    for _, t in ipairs(list) do
        if (not t.faction or t.faction == s.faction) and inTownOf(t, spots) then
            local n = #(training.list or {})
            return format('Plan: train at %s while you\'re in %s%s.', t.name, zone,
                n > 0 and format(' (%d new %s)', n, n == 1 and 'ability' or 'abilities') or '')
        end
    end
end
-- QuestPlan's P.Build, before routing: the due Critical quests' steps away from the ring under way (`homeMap`'s ring)
-- become one trip per zone (`make`/`add` build blocks), and the errands in their towns move onto it: every step of an
-- ordinary trip, only pickups and hand-ins from a bridge's or another Zone ring's trip. Mid-ring (a plan from scratch
-- away from a Hub) nothing moves: the Petal finishes first and the next Hub plans the trip (R.Decide).
local TRIP_KEYS = {stops = true, work = true, value = true, quests = true, xp = true, gold = true, upgrades = true, estimated = true, chainEnds = true}
function R.Critical(blocks, s, make, add, homeMap)
    R.held = nil
    if completionist() then return blocks end
    local current
    for _, b in ipairs(blocks) do if b.ring and b.mapID == homeMap then current = b end end
    if current and R.from and R.from.map == homeMap and not R.MostlyGray(current.mapID, current.quests) then
        R.held = true
        return blocks
    end
    local trips, zones = {}, {}
    for _, b in ipairs(blocks) do
        if b ~= current and not b.bagRun then
            for _, st in ipairs(b.stops) do
                local d = type(st.loc) == 'table' and R.Due(st.row.quest, s)
                if d then
                    local t = trips[st.loc.mapID]
                    if not t then
                        t = {spots = {}, due = {}, dungeon = d, quest = st.row.quest, block = make(st.loc.mapID, P.ZoneName(st.loc))}
                        trips[st.loc.mapID], zones[#zones + 1] = t, st.loc.mapID
                    end
                    t.spots[#t.spots + 1], t.due[st] = st.loc, true
                end
            end
        end
    end
    if not zones[1] then return blocks end
    local function tripFor(st, from)
        local t = trips[type(st.loc) == 'table' and st.loc.mapID]
        if t and t.due[st] then return t end
        if from.bridge or from.ring or from.critical then if st.row.kind == 'objective' then return nil end end
        for _, k in ipairs(zones) do if inTownOf(st.loc, trips[k].spots) then return trips[k] end end
    end
    local out, marker = {}, {}
    for _, b in ipairs(blocks) do
        local rest
        if b ~= current and not b.bagRun then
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
    for _, k in ipairs(zones) do
        local t, b = trips[k], trips[k].block
        local d, data = t.dungeon, ns.ForeverQuestData
        local q = data and data.quests and data.quests[t.quest]
        b.critical, b.siblingOf, b.dungeon = true, marker, d
        b.criticalLine = format('Plan: you\'re within %d levels of %s (%s-%s), so GF goes for %s now, with the other errands in %s.',
            DUE_LEVELS, d.name, tostring(d.lo), tostring(d.hi or '?'), q and q.title or ('quest ' .. t.quest), b.zone)
        b.trainLine = trainLine(s, t.spots, b.zone)
        out[#out + 1] = b
    end
    return out
end
-- QuestPlan's P.Build, once the trips are scored and the bridge weighed: the dungeon trips go first, best first.
function R.CriticalFirst(blocks)
    local list, kept = {}, {}
    for _, b in ipairs(blocks) do if b.critical then list[#list + 1] = b else kept[#kept + 1] = b end end
    if not list[1] then return end
    for i, b in ipairs(list) do blocks[i] = b end
    for i, b in ipairs(kept) do blocks[#list + i] = b end
end
-- R.Decide, standing in a Hub of the ring under way: a Critical quest elsewhere has come due since the order was
-- planned (a level-up out on a Petal, a plan made mid-ring), so the Hub plans afresh. `known` = the quests due when it
-- was planned at a Hub.
function R.DueElsewhere(lock, rows, s, known)
    if completionist() then return false end
    local first, onRing = lock.plan.blocks[1], {}
    for _, b in ipairs(lock.plan.blocks) do
        if b.ringData == first.ringData then for q in pairs(b.quests or {}) do onRing[q] = true end end
    end
    for _, row in ipairs(rows) do
        local q = row.quest
        if type(q) == 'number' and not onRing[q] and not (known and known[q]) and type(row.destination) == 'table' and R.Due(q, s) then return true end
    end
    return false
end
-- R.Lock: the due Critical quests a plan made at a Hub already weighed (none when the plan was made mid-ring).
function R.DueSet(rows, s)
    local due = {}
    if R.held then return due end
    for _, row in ipairs(rows) do if type(row.quest) == 'number' and R.Due(row.quest, s) then due[row.quest] = true end end
    return due
end

-- ---------------------------------------------------------------- dungeon steps, inside and ahead (ticket 16)
-- A quest step picked up or handed in inside a dungeon or raid, and a dungeon quest's objective there, belongs to that
-- dungeon's trip, never a ring or bridge. Outside it waits for the run (QuestPlan's S1.awaits): one line under Later,
-- and the dungeon trip's first stop lists it ahead of time. Inside, the dungeon's steps go first (hand-ins, pickups,
-- then objectives), each with its How line; a quest started by an item that drops there is picked up first. Questing
-- inside never lets go of the order under way (R.Within). The outside steps of a dungeon's series stay where they are.
local NEAR_ENTRANCE, EMPTY = 300, {}
local function questFacts(q) local data = ns.ForeverQuestData return data and data.quests and data.quests[q] end
local function nameKey(name)
    if type(name) ~= 'string' then return nil end
    return (name:lower():gsub('^the ', ''):gsub('[^%w]', ''))
end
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
-- The dungeon a step happens inside, or nil. `inside` (the player is in a dungeon): a pickup from an item in the bags
-- counts too when the quest is that dungeon's (its item drops there).
function R.StepDungeon(row, inside)
    local q = type(row) == 'table' and tonumber(row.quest)
    if not q then return nil end
    local all, f = P.DungeonFacts(), questFacts(q)
    local h = P.HANDIN and P.HANDIN[q]
    if row.kind == 'turnin' and h and h.inside and all[h.inside] then return all[h.inside] end
    local chain = P.DungeonChains()[q]
    local own = f and R.DungeonMaps().byMap[tonumber(f.zoneMapID)]
    local d = own and all[own] or chain and chain.final and chain.dungeon and all[chain.dungeon.name]
    if not d then return nil end
    local ev = ns.QuestLocationEvidence and ns.QuestLocationEvidence[q]
    if row.kind == 'turnin' then
        return own and f.ends and f.ends[1] and not placedOutside(f.ends, ev and ev.endPoints) and d or nil
    elseif row.kind == 'accept' then
        if row.questStarterItem or startsWithItem(f) then return inside and d or nil end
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
    for q, f in pairs(data and data.quests or EMPTY) do
        if type(q) == 'number' and type(f) == 'table' and not f.repeatable and not startsWithItem(f) then
            local d = R.StepDungeon({quest = q, kind = 'accept'})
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
-- QuestPlan's P.Apply, inside a dungeon: takes that dungeon's steps out of the list (they are no part of the plan)
-- and returns them in order, hand-ins first, then pickups, then objectives; nil outside. Adds a pickup step for each
-- quest the dungeon gives out inside that the character can take now (R.InsidePickups).
function R.TakeInside(out, s)
    local here = R.Inside(s)
    if not here then return nil end
    for _, row in ipairs(insidePickups(out, s, here)) do out[#out + 1] = row end
    local taken, kept = {}, {}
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
-- The dungeon trip's first stop, ahead of time: "Plan: inside Ragefire Chasm: hand in Searching for the Lost Satchel;
-- Testing an Enemy's Strength." (the steps waiting for that run, QuestPlan's P.awaiting).
function R.InsideLine(b)
    local d = b and b.critical and b.dungeon
    local list = d and P.awaiting and P.awaiting[d.name]
    if not (list and list.titles[1]) then return nil end
    return format('Plan: inside %s: %s.', d.name, table.concat(list.titles, '; '))
end

-- Fresh Steps on a ring: let go of the order and the place on the ring, so the plan joins at the nearest Hub at once.
local Q = ns.ForeverQuestPlanner
if type(Q) == 'table' and type(Q.Fresh) == 'function' then
    local fresh = Q.Fresh
    Q.Fresh = function(...)
        if P.journey and P.journey.ring then
            P.journey, P.locked, P.cache, P.bagRun = nil, nil, nil, nil
            if E.db then E.db.ringPlace = nil end
        end
        return fresh(...)
    end
end
