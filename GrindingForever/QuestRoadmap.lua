-- Road to 60 (GLOSSARY.md; live-audit 11): the player's own plan played forward from their level to 60. Ring visits
-- in the Band's order for their Journey (ADR 0006), each dungeon where its quests come due, what class training costs
-- on the way, and whether the gold milestones at 40 and 60 will be met. Time, XP and gold are estimates that decide
-- nothing. It uses only GF's offline data (quests, quest givers, rings, rewards, class training, travel), so it works
-- for a new character before anything has been seen. It never orders the step list.
local _, ns = ...
local P, E, V, D = ns.QuestPlan, ns.Forever, ns.QuestValue, ns.PlanData
if not (P and E and V and D and P.FactsSeconds and D.levelXP) then return end

local call, public = E.Call, E.Public
local floor, min, max, abs = math.floor, math.min, math.max, math.abs
local format, concat, sort = string.format, table.concat, table.sort

local MAX_LEVEL = 60
local HARDER = 2                       -- the highest quest level the road reads above 60
local QUEST_OVERHEAD = 90              -- seconds per quest: accept, hand in, walk between camps
local ZONE_CHANGE_SECONDS = 600       -- moving to another ring: flights, finding the camps, settling in
local TRAINING_LOOKBACK = 9           -- untrained ranks older than this many levels are taken as deliberate skips
local HUB_YARDS = 750
local MAX_STRETCHES, MAX_DROP_KILLS = 150, 53 -- stretches (ring visits, mobs), dungeon lines not counted
local MAX_LINES = 60                   -- stretches listed on the road page before "...and N more"
local huge = math.huge
-- Working the whole road out takes 150-500 ms (owner's perf capture, 2026-12-08): too long for one frame.
-- In the game it is worked out a few milliseconds per frame (P.RoadFor); pause() is where the work may stop for the
-- frame. Never inside a pcall or a sort: Lua 5.1 can't pause there.
local ROAD_SLICE_MS = 4
local slice = {n = 0}                  -- the slice under way: {start = ms}, no start outside one
local function pause()
    local start = slice.start
    if not start then return end
    slice.n = slice.n + 1
    if slice.n % 16 == 0 and debugprofilestop() - start >= ROAD_SLICE_MS then coroutine.yield() end
end
local ROAD_REFRESH_SECONDS = 120
local RIDING_SPEED = 11.2              -- yards per second on a first mount, from level 40
local GEAR_HORIZON = 4                 -- levels ahead in which quest-reward gear counts (against what is worn now)
local GEAR_NOTE = 0.15                 -- an upgrade worth naming (as the guide's "Upgrade:" lines)
local CONTINENT_MAPS = {[946] = true, [947] = true, [1414] = true, [1415] = true}
local PVP_WORLDS = {[30] = true, [489] = true, [529] = true}
local CITY_MAPS = {[1453] = true, [1454] = true, [1455] = true, [1456] = true, [1457] = true, [1458] = true}
local CLASS_BITS = {WARRIOR = 1, PALADIN = 2, HUNTER = 4, ROGUE = 8, PRIEST = 16, SHAMAN = 64, MAGE = 128, WARLOCK = 256, DRUID = 1024}
local RACE_BITS = {Human = 1, Orc = 2, Dwarf = 4, NightElf = 8, Scourge = 16, Tauren = 32, Gnome = 64, Troll = 128}

local function num(v) if public(v) and type(v) == 'number' then return v end end
local function hasBit(maskValue, bit)
    if not maskValue or maskValue == 0 or not bit then return true end
    return floor(maskValue / bit) % 2 == 1
end
local function raceBit(s)
    local id = num(s.raceId)
    if id == 95 then return 4294967296 end
    if id == 96 then return 8589934592 end
    return RACE_BITS[tostring(s.race or '')]
end
local function planner() return ns.ForeverQuestPlanner end

-- Faction, race and class rules by GF's own quest rules when loaded, otherwise by the quest's masks.
local function allowed(id, q, s)
    local Q = planner()
    if Q and Q.CharacterAllows then
        local ok, yes = pcall(Q.CharacterAllows, id, s, true)
        if ok then return yes and true or false end
    end
    local side = num(q.side)
    if side == 1 and s.faction ~= 'Alliance' or side == 2 and s.faction ~= 'Horde' then return false end
    return hasBit(num(q.classes), CLASS_BITS[tostring(s.class or ''):upper()]) and hasBit(num(q.races), raceBit(s))
end
local function special(id)
    local data, Q = ns.ForeverQuestData, planner()
    if data and data.professionRequirements and data.professionRequirements[id] then return true end
    return Q and (Q.professionQuests and Q.professionQuests[id] or Q.seasonalQuests and Q.seasonalQuests[id]) and true or false
end

-- Where a quest is picked up and which zone it belongs to: GF's verified quest-giver spots and the quest's own
-- zone first; otherwise the giver's spawn records, which list a spot on every map whose rectangle covers it, so the
-- quest's zone or else the map the spot sits deepest inside is taken.
local function questPlace(id, q)
    local evidence = ns.QuestLocationEvidence and ns.QuestLocationEvidence[id]
    local zone = evidence and num(evidence.zoneMapID)
    if zone and CONTINENT_MAPS[zone] then zone = nil end
    local points = evidence and evidence.startPoints
    if type(points) == 'table' then
        for _, p in ipairs(points) do
            if type(p) == 'table' and p.mapID and p.x and p.y and not CONTINENT_MAPS[p.mapID] then return p, zone or p.mapID end
        end
    end
    local spawns = ns.ForeverQuestData and ns.ForeverQuestData.spawns
    local best, depth
    for _, start in ipairs(spawns and q.starts or {}) do
        if type(start) == 'table' and (start.kind == 'npc' or start.kind == 'object') then
            for _, p in ipairs(spawns[start.kind .. ':' .. tostring(start.id)] or {}) do
                if type(p) == 'table' and p.mapID and p.x and p.y and not CONTINENT_MAPS[p.mapID] and not PVP_WORLDS[p.worldMap or -1] then
                    if zone and p.mapID == zone then return p, zone end
                    local d = min(p.x, 100 - p.x, p.y, 100 - p.y)
                    if not depth or d > depth then best, depth = p, d end
                end
            end
        end
    end
    if best then return best, zone or best.mapID end
    -- No spot of GF's own: the owner's build may carry one (QuestPlan.lua, P.FallbackStart).
    local fallback = P.FallbackStart(id)
    if fallback then return fallback, zone or fallback.mapID end
end
P.QuestPlace = questPlace
-- Quests picked up in a capital but done elsewhere: the zone holding most (60%+) of their objective spots, and a
-- spot there. Spots spread over the world (donations, chests) stay with the city.
local OBJECTIVE_SHARE = 0.6
local function objectiveZone(id, q)
    local evidence = ns.QuestLocationEvidence and ns.QuestLocationEvidence[id]
    local counts, first, total = {}, {}, 0
    local function add(p)
        if type(p) == 'table' and p.mapID and p.x and p.y and not CITY_MAPS[p.mapID] and not CONTINENT_MAPS[p.mapID] and not PVP_WORLDS[p.worldMap or -1] then
            counts[p.mapID] = (counts[p.mapID] or 0) + 1
            first[p.mapID] = first[p.mapID] or p
            total = total + 1
        end
    end
    for _, o in pairs(type(evidence) == 'table' and type(evidence.objectives) == 'table' and evidence.objectives or {}) do
        for _, p in ipairs(type(o) == 'table' and type(o.points) == 'table' and o.points or {}) do add(p) end
    end
    -- No verified spots: where the creatures to kill live, or the creatures that drop the items to collect.
    local data = ns.ForeverQuestData
    if total == 0 and data and data.spawns and type(q) == 'table' then
        for _, o in ipairs(q.objectives or {}) do
            local npcs = {}
            if o.kind == 'kill' and num(o.target) then npcs[1] = o.target
            elseif o.kind == 'item' and num(o.target) then
                for _, src in ipairs(data.itemSources and data.itemSources[o.target] or {}) do
                    if type(src) == 'table' and src.kind == 'npc' and #npcs < 6 then npcs[#npcs + 1] = src.id end
                end
            end
            for _, npc in ipairs(npcs) do
                for _, p in ipairs(data.spawns['npc:' .. tostring(npc)] or {}) do add(p) end
            end
        end
    end
    local best, n = nil, 0
    for map, c in pairs(counts) do if c > n then best, n = map, c end end
    if best and n >= total * OBJECTIVE_SHARE then return best, first[best] end
end
P.ObjectiveZone = objectiveZone
local function questKills(q)
    local n = 0
    for _, o in ipairs(q.objectives or {}) do
        local need = num(o.count) or 1
        if o.kind == 'kill' then n = n + need
        elseif o.kind == 'item' then
            local chance = D.dropChance and D.dropChance[o.target] or 0.4
            n = n + min(MAX_DROP_KILLS, need / max(chance, 0.02))
        end
    end
    return n
end

-- Every quest this character could still do from here to 60 (not done, not in the log, allowed for them), gray ones
-- too: on Leveling the ring visits skip those by the step list's rule (`takeable`).
local function universe(s, dungeonQuests)
    local data = ns.ForeverQuestData
    local list, byId = {}, {}
    if not (data and data.quests) then return list, byId end
    for id, q in pairs(data.quests) do
        pause()
        local kind = q.type or 0
        local level = num(q.level) or num(q.min_level)
        local live = s.quests and s.quests[id]
        if level and level > 0 and level <= MAX_LEVEL + HARDER and (kind == 0 or kind == 81 or kind == 84)
            and not q.repeatable and not q.catalogOnly and not (s.completed and s.completed[id])
            and not (type(live) == 'table' and (live.inLog or live.rewarded == true or live.rewarded == 1))
            and not special(id) and allowed(id, q, s) then
            local inDungeon = kind == 81 or dungeonQuests[id] == true or (D.instanceAreas and D.instanceAreas[q.zone_area or 0]) == true
            local point, zone, city, cityPoint
            if not inDungeon then point, zone = questPlace(id, q) end
            -- Picked up in a capital, done in a zone: it belongs to that zone, with the capital as its pickup stop.
            if point and CITY_MAPS[zone or point.mapID] then
                local objZone, objPoint = objectiveZone(id, q)
                if objZone then city, cityPoint, point, zone = zone or point.mapID, point, objPoint, objZone end
            end
            if point or inDungeon then
                local xp = num(q.xp) or P.CurveAt(D.questXP, level) or 0
                local rec = {id = id, q = q, level = level, min = num(q.min_level) or level, xp = xp,
                    money = num(q.money_copper) or P.CurveAt(D.questMoney, level) or 0, kills = questKills(q),
                    work = P.FactsSeconds(q, P.KillSeconds(q)) + QUEST_OVERHEAD, dungeon = inDungeon, point = point, zone = zone,
                    city = city, cityPoint = cityPoint}
                list[#list + 1], byId[id] = rec, rec
            end
        end
    end
    sort(list, function(a, b) return a.level < b.level or a.level == b.level and a.id < b.id end)
    return list, byId
end

local function finished(id, s, done)
    if done[id] or (s.completed and s.completed[id]) then return true end
    local live = s.quests and s.quests[id]
    return type(live) == 'table' and (live.rewarded == true or live.rewarded == 1 or live.inLog == true) or false
end
-- Chains: required quests done (here or earlier in the plan), breadcrumbs skipped once their target is done.
local function unlocked(rec, s, done)
    local q, any, matched = rec.q, false, false
    for _, p in ipairs(q.prerequisites or {}) do
        if not p.breadcrumb and type(p.pre) == 'number' then
            local ok = finished(abs(p.pre), s, done)
            if p.mode == 'all' then
                if not ok then return false end
            else any, matched = true, matched or ok end
        end
    end
    if any and not matched then return false end
    if q.availableUntilCompleted and finished(q.availableUntilCompleted, s, done) then return false end
    if q.availableStartingWith and not finished(q.availableStartingWith, s, done) then return false end
    local Q = planner()
    for _, later in ipairs(Q and Q.breadcrumbs and Q.breadcrumbs[rec.id] or {}) do
        if finished(later, s, done) then return false end
    end
    -- Quests that shut it off (RingPlan.lua, zone-rings 32 and 33): another version of its set, or a quest that shuts
    -- it off one way, done here or earlier on the road, and it's gone (Camping 101 at one Hub, not at every one; one
    -- Escape quest, not both; no New Horde after Cutting Teeth).
    for _, other in ipairs(ns.RingPlan and ns.RingPlan.ShutOffBy(rec.id) or {}) do
        if finished(other, s, done) then return false end
    end
    return true
end

-- ---------------------------------------------------------------- the simulation
local function killXP(level) return 45 + 5 * level end
local function questXP(rec, level)
    local mobs = rec.level >= level - 4 and 1 or 0.3
    return V.XPAt(rec.xp, rec.level, level) + rec.kills * killXP(level) * mobs
end
-- Gold a kill brings: coin, plus the vendor value of what it drops (owner's build: Everloot loot with client sell prices).
local function coinPerKill(level)
    return (D.coinPerKill and P.CurveAt(D.coinPerKill, level) or 0) + (D.vendorPerKill and P.CurveAt(D.vendorPerKill, level) or 0)
end
local function questGold(rec, level) return rec.money + rec.kills * coinPerKill(level) end
-- Quest-reward gear: an upgrade over what the character wears now, judged as in the guide (QuestValue: stats
-- weighted for the role, armor and weapon types, required level). Only for the next few levels: further on the
-- character's gear will have changed. Boss drops never count.
local function questGear(rec, st, s)
    if st.level > st.gearUntil then return 0 end
    if rec.gear == nil then
        local ok, qv = pcall(V.Score, rec.id, {level = st.level, class = s.class, skills = s.skills, quests = s.quests})
        local gear = ok and type(qv) == 'table' and num(qv.gear) or 0
        rec.gear, rec.gearReason = gear, gear >= GEAR_NOTE and qv.reason or nil
    end
    return rec.gear
end
-- Gray at the road's level and not kept, by the step list's rule (QuestPlan.lua P.IsGray, P.Obsolete): Critical
-- quests and gray quests whose chain opens a quest still worth doing stay.
local function grayOut(rec, st)
    if not P.IsGray(rec.id, st.sim) then return false end
    return P.Obsolete(rec.id, st.sim, true, st.pace) ~= nil
end
-- A quest the player could take at the road's level, by the step list's rules for their Journey: its required level
-- met and its chain open; on Leveling not gray (Completionist takes gray ones too). Dungeon quests are never questing.
local function takeable(rec, st, s)
    if st.done[rec.id] or rec.dungeon or rec.min > st.level or not unlocked(rec, s, st.done) then return false end
    return st.completionist or not grayOut(rec, st)
end
local function worldXY(p)
    if p.worldX and p.worldY then return p.worldMap or 0, p.worldX, p.worldY end
    local w = P.World(p)
    if w then return w[1], w[2], w[3] end
end
-- The densest spot of quest givers among these quests: where a zone's questing starts.
local function hubOf(recs)
    local best, bestCount
    for _, a in ipairs(recs) do
        local i, x, y = worldXY(a.point)
        if i then
            local count = 0
            for _, b in ipairs(recs) do
                local j, u, v = worldXY(b.point)
                if j == i and (u - x) ^ 2 + (v - y) ^ 2 <= HUB_YARDS * HUB_YARDS then count = count + 1 end
            end
            if not bestCount or count > bestCount then best, bestCount = a.point, count end
        end
    end
    return best
end

local function levelUp(st, xp)
    st.into = st.into + xp
    while st.level < MAX_LEVEL do
        local need = (D.levelXP[st.level] or 0) * st.scale
        if need <= 0 or st.into < need then break end
        st.into = st.into - need
        st.level = st.level + 1
        st.reached[#st.reached + 1] = st.level
    end
    if st.level >= MAX_LEVEL then st.into = 0 end
    st.sim.level = st.level
end
local function complete(st, rec, chapter, s)
    st.done[rec.id] = true
    if rec.city then
        chapter.cityPickups = chapter.cityPickups or {city = rec.city, point = rec.cityPoint, ids = {}}
        if rec.city == chapter.cityPickups.city then chapter.cityPickups.ids[#chapter.cityPickups.ids + 1] = rec.id end
    end
    if s then questGear(rec, st, s) end
    if rec.gearReason and st.level <= st.gearUntil then
        chapter.upgrades = chapter.upgrades or {}
        chapter.upgrades[#chapter.upgrades + 1] = rec.gearReason
    end
    local xp, g = questXP(rec, st.level), questGold(rec, st.level)
    chapter.xp, chapter.gold, chapter.quests = chapter.xp + xp, chapter.gold + g, chapter.quests + 1
    chapter.seconds = chapter.seconds + rec.work
    if #chapter.ids < 6 then chapter.ids[#chapter.ids + 1] = rec.id end
    st.gold = st.gold + g
    levelUp(st, xp)
end

local function newChapter(kind, st, extra)
    local c = {kind = kind, from = st.level, xp = 0, gold = 0, quests = 0, seconds = 0, ids = {}}
    for k, v in pairs(extra or {}) do c[k] = v end
    return c
end
-- A zone visit picks up the flight paths there (GF suggests each one when the character is close): flight masters
-- in GF's data for that zone, and flight points from the character's flight map close to where the visit centres.
local NODE_PICKUP_YARDS = 1500
local function pickUpFlights(st, s, mapID, c, centre)
    local function add(p)
        local _, d = P.NearestSpot(p.w, st.flights)
        if not d or d > P.FlightMatchYards then
            st.flights[#st.flights + 1] = p
            c.flights = c.flights or {}
            c.flights[#c.flights + 1] = p.name
        end
    end
    for _, fm in ipairs(P.FlightMasters(s.faction)) do
        if fm.mapID == mapID then add(fm) end
    end
    local w = centre and P.World(centre)
    if w then
        local _, all = P.KnownFlights(s)
        for _, node in ipairs(all) do
            if not node.known and node.name and node.w[1] == w[1]
                and (node.w[2] - w[2]) ^ 2 + (node.w[3] - w[3]) ^ 2 <= NODE_PICKUP_YARDS * NODE_PICKUP_YARDS then add(node) end
        end
    end
end
-- ---------------------------------------------------------------- rings (live-audit 11)
local function rp() return ns.RingPlan end
-- The ring a quest is worked on: the ring of its zone (a Capital's quests on its Host Zone's ring, a zone whose Petals
-- another ring carries on that ring), or nil when its zone has no ring for the faction: then it is not on the road.
local function ringOfQuest(rec)
    local R = rp()
    local map = rec.zone and R.HostMap(rec.zone)
    return map and R.Has(map) and map or nil
end
-- The ring's Hub nearest to where the road stands, and the travel seconds to it (nil without a place).
local function nearestHub(st, s, map, ring)
    local best, bestT
    for _, h in ipairs(type(ring) == 'table' and ring.hubs or {}) do
        local spot = rp().HubSpot(h, map)
        local t = st.pos and P.TravelSeconds(st.pos, spot, st.speed, s.faction, st.flights) or nil
        if not best or t and (not bestT or t < bestT) then best, bestT = spot, t end
    end
    return best, bestT
end
-- The ring the plan leads with (live-audit 05 and 17): on Completionist the zone they work (R.ZoneTarget); else the
-- ring of the Petal lock, of the zone they stand in, or of the saved place (R.Current's order). nil: on no ring.
local function startRing(s)
    local R = rp()
    if not (R and R.Rings()) then return nil end
    if E.db and E.db.journey == 'Completionist' then return R.ZoneTarget(s) end
    local lock = R.CurrentLock()
    if lock and R.Has(lock.map) then return lock.map end
    local pos = type(s.position) == 'table' and s.position.mapID
    local here = pos and R.HostMap(pos)
    if here and R.Has(here) then return here end
    local saved = E.db and E.db.ringPlace
    if type(saved) == 'table' and saved.map and R.Has(saved.map) then return saved.map end
end
-- The Band's next ring from where the last visit ended (ADR 0006; the rule R.Next uses, RingPlan.lua R.BandOrder): a
-- Branch held (a Branch quest done in the visit just ended), else the nearest ring with quests at the level, else the
-- ring first in questing order. Only rings with a quest to take now; Completionist never goes back to a ring it visited.
local function nextRing(st, s, byRing, held)
    local R = rp()
    local all, list, facts = R.Rings(), {}, {}
    for map, recs in pairs(byRing) do
        if not (st.completionist and st.visited[map]) then
            local any, atLevel, lowest = false, false, nil
            for _, rec in ipairs(recs) do
                pause()
                if takeable(rec, st, s) then
                    any = true
                    if not lowest or rec.level < lowest then lowest = rec.level end
                    if not atLevel and not P.IsGray(rec.id, st.sim) then atLevel = true end
                end
            end
            if any then
                pause()
                local _, t = nearestHub(st, s, map, all[map])
                list[#list + 1] = map
                facts[map] = {all[map], atLevel, lowest, t or huge}
            end
        end
    end
    R.BandOrder(list, held, function(map) local f = facts[map] return f[1], f[2], f[3], f[4], map end)
    return list[1]
end
-- One visit to a ring: every quest the player can take there at the road's level, again while the visit opens more
-- (follow-ups, level-ups), until it has nothing left to take. Returns the stretch and the quests done.
local function doRing(st, s, map, ring, recs)
    local hub, travel = nearestHub(st, s, map, ring)
    local c = newChapter('zone', st, {mapID = map, zone = ring.zone or P.ZoneName({mapID = map}), hub = hub})
    c.seconds = (travel or 0) + (map ~= st.ring and ZONE_CHANGE_SECONDS or 0)
    local doneHere = {}
    repeat
        local any = false
        for _, rec in ipairs(recs) do
            pause()
            if st.level < MAX_LEVEL and takeable(rec, st, s) then
                complete(st, rec, c, s)
                doneHere[#doneHere + 1] = rec
                any = true
            end
        end
    until not any
    st.visited[map], st.ring = true, map
    if (st.seenAt[map] or 0) < st.level then st.seenAt[map] = st.level end
    if doneHere[1] then
        st.pos = hubOf(doneHere) or hub or st.pos
        pickUpFlights(st, s, map, c, st.pos)
    end
    st.visitEnd[map] = st.visitEnd[map] or st.level
    return c, doneHere
end

-- Dungeons (live-audit 11, owner's Q4): a line after the stretch in which each comes due (its lowest level minus
-- R.DUE_LEVELS, as R.Due; never once outleveled), two at once in the dungeon rule's order (P.SortDungeons). It says
-- which of its quests are picked up on the way (the giver's Hub on a ring visited by then at the quest's level), which
-- Prepare Quests would fetch on the Dungeon run ("Trip to fetch", by town; zone-rings 31), and how many are picked up
-- inside or started by a drop. No trip is counted: the run adds no XP, gold or time, the road counts questing.
local function townOf(map, point)
    local ring = rp().Rings()[map]
    local best, bestD
    local a = P.World(point)
    for _, h in ipairs(type(ring) == 'table' and ring.hubs or {}) do
        local b = P.World(rp().HubSpot(h, map))
        if a and b and a[1] == b[1] then
            local d = (a[2] - b[2]) ^ 2 + (a[3] - b[3]) ^ 2
            if not bestD or d < bestD then best, bestD = h.name, d end
        end
    end
    return best or P.ZoneName({mapID = map})
end
local function questTitle(id)
    local q = ns.ForeverQuestData and ns.ForeverQuestData.quests and ns.ForeverQuestData.quests[id]
    return q and q.title or ('Quest ' .. id)
end
-- lineAt: the level the line sits at (its stretch's end); dueFrom: the level it comes due.
local function dungeonLine(st, name, d, byId, lineAt, dueFrom)
    local R = rp()
    local c = newChapter('dungeon', st, {zone = name, lo = d.lo, hi = d.hi, due = dueFrom, entrance = d.entrance, facts = d,
        onWay = {}, trips = {}, inside = 0})
    c.from, c.to = lineAt, lineAt
    local seen, towns = {}, {}
    for _, ref in ipairs(type(d.quests) == 'table' and d.quests or {}) do
        local id = type(ref) == 'table' and num(ref.id) or num(ref)
        local side = type(ref) == 'table' and ref.faction or nil
        local rec = id and (side == nil or side == st.sim.faction) and byId[id]
        -- What Prepare Quests would fetch (zone-rings 31): never a paid-for or holiday quest; one started by a drop is
        -- counted, never fetched.
        local why = rec and R.NotFetched and R.NotFetched(id)
        if rec and why ~= 'never' and not st.done[id] and not seen[id] then
            seen[id] = true
            c.quests = c.quests + 1
            if #c.ids < 6 then c.ids[#c.ids + 1] = id end
            local point, zone
            if why ~= 'drop' and not R.StepDungeon({quest = id, kind = 'accept'}, true) then point = questPlace(id, rec.q) end
            -- The giver's own map (a dungeon quest's zone is the dungeon's map), on its Host Zone's ring.
            zone = point and point.mapID
            local map = zone and R.HostMap(zone)
            if why == 'drop' then c.drops = (c.drops or 0) + 1
            elseif not point then c.inside = c.inside + 1
            elseif R.Has(map) and (st.seenAt[map] or 0) >= rec.min then c.onWay[#c.onWay + 1] = questTitle(id)
            else
                local town = R.Has(map) and townOf(map, point) or P.ZoneName({mapID = zone})
                local trip = towns[town]
                if not trip then
                    trip = {town = town, titles = {}}
                    towns[town] = trip
                    c.trips[#c.trips + 1] = trip
                end
                trip.titles[#trip.titles + 1] = questTitle(id)
            end
        end
    end
    return c.quests > 0 and c or nil
end
local function addDungeons(st, c, facts, byId, chapters)
    if not rp() then return end
    local dueLevels, due = rp().DUE_LEVELS, {}
    for name, d in pairs(facts) do
        local lo = num(d.lo)
        if lo and not st.lined[name] then
            local at = max(1, lo - dueLevels)
            if at <= c.to and (num(d.hi) or MAX_LEVEL) >= max(c.from, at) then
                st.lined[name] = true
                due[#due + 1] = dungeonLine(st, name, d, byId, c.to, at)
            end
        end
    end
    P.SortDungeons(due, st.sim, function(x) return x.facts, nil, x.zone end)
    for _, line in ipairs(due) do chapters[#chapters + 1] = line end
end

local function doGrind(st)
    local c = newChapter('grind', st, {zone = 'mobs at your level'})
    local need = max(0, (D.levelXP[st.level] or 0) * st.scale - st.into)
    local kills = need / killXP(st.level)
    c.seconds = kills * P.KillSeconds()
    c.xp, c.gold = need, kills * coinPerKill(st.level)
    st.gold = st.gold + c.gold
    levelUp(st, need + 1)
    return c
end

-- Gathering on the way: what the character's gathering professions bring in during a stretch (not in dungeons).
local function gatherOnTheWay(s, c, road)
    if c.kind == 'dungeon' then return 0 end
    local g = P.GatherPerHour(s, c.from) * c.seconds / 3600
    road.gatherGold = (road.gatherGold or 0) + g
    return g
end

local function milestoneCost(s, key)
    local class = tostring(s.class or ''):upper()
    for _, m in ipairs(D.milestones or {}) do
        if m.key == key then
            if m.exempt and m.exempt[class] then return 0, m end
            local riding = s.skills and s.skills.Riding
            local rank = type(riding) == 'table' and num(riding.rank) or 0
            if key == 'riding' and rank >= 75 or key == 'epicriding' and rank >= 150 then return 0, m end
            return m.copper + (m.firstMountFree and 0 or (m.mount or 0)), m
        end
    end
    return 0
end

-- The whole road from here to 60: chapters (zones, dungeons, grinding), class training and the gold forecast.
-- Sea crossings sit at chapter boundaries (Stage 2): a chapter on another continent than the one before starts with the
-- crossing (the ship, zeppelin or tram closest to both chapters' hubs), and the class training due by then.
local function crossingLeg(a, b, faction)
    local p, q = P.World(a), P.World(b)
    if not (p and q) or p[1] == q[1] then return nil end
    local best, bestD
    for _, t in ipairs(D.transports or {}) do
        if t.faction == 'Neutral' or t.faction == faction then
            local f, g = P.World(t.from), P.World(t.to)
            if f and g and f[1] == p[1] and g[1] == q[1] then
                local d = math.sqrt((f[2] - p[2]) ^ 2 + (f[3] - p[3]) ^ 2) + math.sqrt((g[2] - q[2]) ^ 2 + (g[3] - q[3]) ^ 2)
                if not bestD or d < bestD then best, bestD = t, d end
            end
        end
    end
    return best or {}
end
local function markCrossings(road, s)
    local prev, since = nil, road.start
    for _, c in ipairs(road.chapters) do
        -- Dungeons are optional, so the crossing goes with the questing chapter that needs it.
        local point = c.kind == 'zone' and c.hub or nil
        if point then
            local leg = prev and crossingLeg(prev, point, s.faction)
            if leg then
                local cost = 0
                for _, t in ipairs(road.training) do if t.level > since and t.level <= c.from then cost = cost + t.cost end end
                c.cross = {kind = leg.kind, from = leg.from and leg.from.name, to = leg.to and leg.to.name, training = cost}
                since = c.from
            end
            prev = point
        end
    end
end
function P.Roadmap(s, plan)
    local level = num(s.level) or 1
    -- st.sim: the character at the road's level, for the step list's gray rule. visited, seenAt (highest level on each
    -- ring so far), visitEnd (level the first visit ended at), lined (dungeons given their line).
    local st = {level = level, into = 0, scale = 1, gold = num(s.money) or 0, done = {}, reached = {},
        speed = P.RunSpeed(s), pos = s.position, flights = {}, gearUntil = level + GEAR_HORIZON,
        sim = setmetatable({level = level}, {__index = s}), pace = plan and plan.pace or P.Pace(s),
        completionist = E.db ~= nil and E.db.journey == 'Completionist', visited = {}, seenAt = {}, visitEnd = {}, lined = {}}
    -- Standing on a ring already: its first visit costs no change of ring.
    st.ring = rp() and type(s.position) == 'table' and s.position.mapID and rp().HostMap(s.position.mapID) or nil
    for i, p in ipairs((P.KnownFlights(s))) do st.flights[i] = p end
    local cap, table60 = num(call(UnitXPMax, 'player')), D.levelXP[level]
    if cap and table60 and cap > 0 and cap / table60 > 0.5 and cap / table60 < 2 then st.scale = cap / table60 end
    if num(call(UnitLevel, 'player')) == level then st.into = num(call(UnitXP, 'player')) or 0 end
    local road = {level = level, chapters = {}, training = {}, start = level, gold = st.gold}
    if level >= MAX_LEVEL then
        local list = universe(s, {})
        local open, gold = 0, 0
        for _, rec in ipairs(list) do
            if not rec.dungeon and rec.level >= MAX_LEVEL - 6 then open, gold = open + 1, gold + rec.money end
        end
        road.atMax = {gold = st.gold, need = milestoneCost(s, 'epicriding'), open = open, questGold = gold}
        return road
    end
    -- The quests already in the log come first: the current trips.
    if plan and plan.blocks and #plan.blocks > 0 then
        local c = newChapter('log', st, {zone = plan.blocks[1].zone})
        for _, b in ipairs(plan.blocks) do
            c.xp, c.gold, c.seconds = c.xp + b.xp, c.gold + b.gold, c.seconds + b.minutes * 60
            c.quests = c.quests + #b.route
            if b.mapID then pickUpFlights(st, s, b.mapID, c, b.last) end
        end
        c.gold = c.gold + gatherOnTheWay(s, c, road)
        st.gold = st.gold + c.gold
        levelUp(st, c.xp)
        c.to = st.level
        road.chapters[1] = c
        st.pos = plan.blocks[#plan.blocks].last or st.pos
    end
    local facts = P.DungeonFacts and P.DungeonFacts() or {}
    local dungeonQuests = {}
    for _, d in pairs(facts) do
        for _, q in ipairs(type(d.quests) == 'table' and d.quests or {}) do
            local id = type(q) == 'table' and num(q.id) or num(q)
            if id then dungeonQuests[id] = true end
        end
    end
    local list, byId = universe(s, dungeonQuests)
    -- Each ring's quests, lowest level first. A quest in a zone with no ring for the faction is not on the road.
    local byRing, all = {}, rp() and rp().Rings()
    for _, rec in ipairs(all and list or {}) do
        local map = not rec.dungeon and ringOfQuest(rec)
        if map then
            local bucket = byRing[map] or {}
            byRing[map] = bucket
            bucket[#bucket + 1] = rec
        end
    end
    -- Class spells the character can learn now count as learned for the ranks that follow.
    road.trainingKnown, road.classQuests = {}, {}
    local classQuests = P.ClassQuestList and P.ClassQuestList(s) or {}
    local function learnClassQuests(lv, exact)
        for _, v in ipairs(classQuests) do
            if (exact and v.level == lv or not exact and v.level <= lv) and not road.trainingKnown[v.spell] then
                road.trainingKnown[v.spell] = true
                if v.level > level then road.classQuests[#road.classQuests + 1] = v end
            end
        end
    end
    learnClassQuests(level, false)
    P.ClassSpells(s, 1, level - TRAINING_LOOKBACK - 1, road.trainingKnown)
    local _, nowCost = P.ClassSpells(s, level - TRAINING_LOOKBACK, level, road.trainingKnown)
    road.trainingNow = nowCost or 0
    local spent40, spent60 = false, false
    if road.chapters[1] then addDungeons(st, road.chapters[1], facts, byId, road.chapters) end
    -- The ring the plan leads with first, then each next ring by the Band; with nothing to take on any ring, mobs at
    -- the player's level until a quest opens.
    -- Branches the player holds now count for the first pick, as in the step list (R.Next: quests in the log).
    local map, held = all and startRing(s), {}
    for id, live in pairs(s.quests or {}) do
        if type(live) == 'table' and (live.inLog == true or live.inLog == 1) then held[id] = true end
    end
    local stretches = 0
    while st.level < MAX_LEVEL and stretches < MAX_STRETCHES do
        stretches = stretches + 1
        pause()
        map = map or all and nextRing(st, s, byRing, held)
        local c
        if map then
            local doneHere
            c, doneHere = doRing(st, s, map, all[map], byRing[map] or {})
            held = {}
            for _, rec in ipairs(doneHere) do held[rec.id] = true end
            -- The ring they stand on with nothing to take now: no stretch, the Band picks.
            if not doneHere[1] then c = nil end
        else
            c = doGrind(st)
        end
        map = nil
        if c then
            local gathered = gatherOnTheWay(s, c, road)
            c.gold, st.gold = c.gold + gathered, st.gold + gathered
            c.to = st.level
            road.chapters[#road.chapters + 1] = c
            addDungeons(st, c, facts, byId, road.chapters)
        end
        -- Class training and milestones at the levels reached in this chapter.
        for _, lv in ipairs(st.reached) do
            learnClassQuests(lv, true)
            local _, cost = P.ClassSpells(s, lv, lv, road.trainingKnown)
            if tostring(s.class or ''):upper() == 'WARLOCK' then
                for _, tome in ipairs(D.warlockTomes or {}) do
                    if tome.level == lv then cost = (cost or 0) + tome.cost end
                end
            end
            if cost and cost > 0 then
                road.training[#road.training + 1] = {level = lv, cost = cost}
                st.gold = st.gold - cost
            end
            if lv == 40 and not spent40 then
                spent40 = true
                st.speed = max(st.speed, RIDING_SPEED)
                local riding, dual = milestoneCost(s, 'riding'), milestoneCost(s, 'dualspec')
                road.at40 = {gold = st.gold, need = riding + dual,
                    label = riding > 0 and dual > 0 and 'riding and dual spec' or riding > 0 and 'riding' or 'dual spec'}
                local need = riding + dual
                st.gold = st.gold - need
            elseif lv == 60 and not spent60 then
                spent60 = true
                road.at60 = {gold = st.gold, need = milestoneCost(s, 'epicriding')}
            end
        end
        st.reached = {}
    end
    -- Completionist: each ring's quests that opened after its visit (it never goes back), in the order of the visits.
    if st.completionist then
        road.leftBehind = {}
        for _, c in ipairs(road.chapters) do
            local ended = c.kind == 'zone' and st.visitEnd[c.mapID]
            if ended then
                st.visitEnd[c.mapID] = nil
                local count, opens = 0, nil
                for _, rec in ipairs(byRing[c.mapID] or {}) do
                    if not st.done[rec.id] and rec.min > ended then
                        count = count + 1
                        if not opens or rec.min < opens then opens = rec.min end
                    end
                end
                if count > 0 then road.leftBehind[#road.leftBehind + 1] = {zone = c.zone, count = count, level = opens} end
            end
        end
    end
    -- Merge back-to-back stretches on the same ring (no visit marks: the level range says it all).
    local merged = {}
    for _, c in ipairs(road.chapters) do
        local last = merged[#merged]
        if last and last.kind == 'zone' and c.kind == 'zone' and last.mapID == c.mapID then
            last.to, last.xp, last.gold, last.quests, last.seconds = c.to, last.xp + c.xp, last.gold + c.gold, last.quests + c.quests, last.seconds + c.seconds
            for _, key in ipairs({'flights', 'upgrades'}) do
                for _, v in ipairs(c[key] or {}) do
                    last[key] = last[key] or {}
                    last[key][#last[key] + 1] = v
                end
            end
            local pick = c.cityPickups
            if pick and not last.cityPickups then last.cityPickups = pick
            elseif pick and last.cityPickups.city == pick.city then
                for _, id in ipairs(pick.ids) do last.cityPickups.ids[#last.cityPickups.ids + 1] = id end
            end
        elseif last and last.kind == 'grind' and c.kind == 'grind' then
            last.to, last.xp, last.gold, last.seconds = c.to, last.xp + c.xp, last.gold + c.gold, last.seconds + c.seconds
        else
            merged[#merged + 1] = c
        end
    end
    road.chapters = merged
    markCrossings(road, s)
    road.seconds = 0
    for _, c in ipairs(merged) do road.seconds = road.seconds + c.seconds end
    road.endGold = st.gold
    return road
end

-- ---------------------------------------------------------------- text
local function hours(seconds)
    local h = seconds / 3600
    return h < 1 and format('%d min', floor(seconds / 60 + 0.5)) or format('%.1f h', h)
end
local function levels(c)
    return c.from == c.to and tostring(c.from) or format('%d-%d', c.from, c.to)
end
local function money(copper)
    return copper < 0 and ('-' .. V.Money(-copper)) or V.Money(copper)
end
function P.ChapterText(c)
    if c.kind == 'log' then
        return format('%s your quest log (%d steps in %s and more), about %s', levels(c), c.quests, c.zone, hours(c.seconds))
    elseif c.kind == 'dungeon' then
        -- "Wailing Caverns (dungeon, your choice), due from level 14: 7 quests. Picked up on the way: ... Trip to fetch:
        -- The Crossroads: ...; Orgrimmar: ... 2 picked up inside" (no XP, gold or time: the road counts questing only).
        local parts = {format('%s (dungeon, your choice), due from level %d: %d %s', c.zone, c.due or c.from, c.quests,
            c.quests == 1 and 'quest' or 'quests')}
        if c.onWay and c.onWay[1] then parts[#parts + 1] = 'Picked up on the way: ' .. concat(c.onWay, ', ') end
        local trips = {}
        for _, t in ipairs(c.trips or {}) do trips[#trips + 1] = t.town .. ': ' .. concat(t.titles, ', ') end
        if trips[1] then parts[#parts + 1] = 'Trip to fetch: ' .. concat(trips, '; ') end
        if (c.inside or 0) > 0 then parts[#parts + 1] = format('%d picked up inside', c.inside) end
        if (c.drops or 0) > 0 then parts[#parts + 1] = format('%d started by a drop', c.drops) end
        return concat(parts, '. ')
    elseif c.kind == 'grind' then
        return format('%s no quests left for these levels: kill mobs at your level or run dungeons, about %s', levels(c), hours(c.seconds))
    end
    local pick = c.cityPickups and #c.cityPickups.ids > 0 and c.cityPickups
    return format('%s %s: %d quests, about %s, +%s XP, %s%s%s', levels(c), c.zone, c.quests, hours(c.seconds), P.Thousands(c.xp), money(c.gold),
        pick and format('; pick up %d of them in %s first', #pick.ids, P.ZoneName({mapID = pick.city})) or '', P.CrossText(c, '; '))
end
-- A chapter across the sea starts with the crossing, bundled with the class training due before sailing (Stage 2).
function P.CrossText(c, lead)
    local x = c and c.cross
    if not x then return '' end
    local how = x.from and x.to and format('cross the sea by %s from %s to %s', x.kind or 'boat', x.from, x.to) or 'cross the sea'
    return (lead or '') .. how .. (x.training > 0 and format(', training first (%s)', V.Money(x.training)) or '')
        .. (c.flights and c.flights[1] and ', picking up the flight paths there' or '')
end
local function trainingText(road)
    local bands, order = {}, {}
    for _, t in ipairs(road.training) do
        local band = floor(t.level / 10) * 10
        if not bands[band] then bands[band] = 0; order[#order + 1] = band end
        bands[band] = bands[band] + t.cost
    end
    local parts = {}
    for _, band in ipairs(order) do
        local lo, hi = max(band, road.start + 1), min(band + 9, MAX_LEVEL)
        parts[#parts + 1] = (lo == hi and tostring(lo) or format('%d-%d', lo, hi)) .. ' ' .. V.Money(bands[band])
    end
    local now = (road.trainingNow or 0) > 0 and format('Untrained now: %s. ', V.Money(road.trainingNow)) or ''
    if #parts == 0 then return now ~= '' and now or nil end
    return now .. 'Class training on the way: ' .. concat(parts, ', ') .. '.'
end
-- What the gold forecasts count, in words.
local function counted(road)
    local parts = {'quest money'}
    if D.coinPerKill then parts[#parts + 1] = 'coin' end
    if D.vendorPerKill then parts[#parts + 1] = 'vendor trash' end
    if (road.gatherGold or 0) > 0 then parts[#parts + 1] = 'gathering on the way' end
    if #parts == 1 then return 'only quest money is' end
    return 'only ' .. concat(parts, ', ', 1, #parts - 1) .. ' and ' .. parts[#parts] .. ' are'
end
local function milestoneText(at, level, label, road)
    if not at or at.need <= 0 then return nil end
    local short = at.need - at.gold
    if short <= 0 then
        return format('Level %d: forecast %s, enough for %s (%s).', level, money(at.gold), label, V.Money(at.need))
    end
    local from = (road.gatherGold or 0) > 0 and 'crafting, the auction house or farming (GF suggests a session when you fall behind)'
        or 'gathering, crafting, the auction house or farming (GF suggests a session when you fall behind)'
    return format('Level %d: forecast %s of %s for %s: about %s more to raise from %s (%s counted here).',
        level, money(max(0, at.gold)), V.Money(at.need), label, V.Money(short), from, counted(road))
end
-- Professions on the way: the pace (skill for the level) at 40, 50 and 60, and when the next rank can be trained.
local PROFESSION_CHECKS = {40, 50, 60}
local function professionLines(s, level)
    local names, lines = {}, {}
    for name, skill in pairs(s.skills or {}) do
        if P.ProfessionPace(name, level) and type(skill) == 'table' and num(skill.rank) then names[#names + 1] = name end
    end
    sort(names)
    for _, name in ipairs(names) do
        local skill = s.skills[name]
        local rank = num(skill.rank)
        if rank < 300 then
            local parts = {}
            for _, lv in ipairs(PROFESSION_CHECKS) do
                if lv > level then
                    local pace, band = P.ProfessionPace(name, lv)
                    if pace then parts[#parts + 1] = format('%d by %d%s', pace, lv, band and (' (' .. band.name .. ')') or '') end
                end
            end
            local cap = num(skill.cap) or (rank > 225 and 300 or rank > 150 and 225 or rank > 75 and 150 or 75)
            local gate
            for _, g in ipairs(D.rankGates or {}) do
                if g.cap > cap then gate = g break end
            end
            local text = format('%s %d: pace %s', name, rank, #parts > 0 and concat(parts, ', ') or 'up to 300')
            if gate then text = text .. format('; next rank (up to %d) from level %d with skill %d', gate.cap, gate.level, gate.skill) end
            lines[#lines + 1] = '  ' .. text .. '.'
        end
    end
    return lines
end
-- Lines for /gfg road (and the short form for /gfg plan).
function P.RoadLines(road, short, s)
    local lines = {}
    if not road then return lines end
    if road.level >= MAX_LEVEL then
        lines[1] = 'Road to 60: you are there.'
        local m = road.atMax
        if m and m.need > 0 then
            lines[#lines + 1] = format('  Epic riding: %s of %s.', V.Money(m.gold), V.Money(m.need))
        end
        if m and m.open > 0 then
            lines[#lines + 1] = format('  %d quests for level %d+ are still open, worth about %s in quest money; "Show the plan" on GF\'s options page shows dungeon reminders.',
                m.open, MAX_LEVEL - 6, V.Money(m.questGold))
        end
        return lines
    end
    local shown = 0
    for i, c in ipairs(road.chapters) do
        if short and shown >= 3 then break end
        if not (short and c.kind == 'log') then
            lines[#lines + 1] = (shown == 0 and short and 'Road to 60: ' or '  ') .. P.ChapterText(c) .. '.'
            shown = shown + 1
        end
        if not short and i >= MAX_LINES and i < #road.chapters then lines[#lines + 1] = format('  ...and %d more stretches.', #road.chapters - i) break end
    end
    if short then
        lines[#lines + 1] = format('  About %s of play to 60; "Show the road to 60" on GF\'s options page shows the whole route, training and gold.', hours(road.seconds))
        return lines
    end
    -- Completionist: "Left behind: Durotar 2 quests at level 24, The Barrens 5 at 30, ..." (opened after the visit).
    if road.leftBehind and road.leftBehind[1] then
        local parts = {}
        for i, l in ipairs(road.leftBehind) do
            parts[i] = i == 1 and format('%s %d %s at level %d', l.zone, l.count, l.count == 1 and 'quest' or 'quests', l.level)
                or format('%s %d at %d', l.zone, l.count, l.level)
        end
        lines[#lines + 1] = 'Left behind: ' .. concat(parts, ', ') .. '.'
    end
    table.insert(lines, 1, format('Road to 60 from level %d (estimates from GF\'s quest data; quests you have done are skipped):', road.level))
    local training = trainingText(road)
    if training then lines[#lines + 1] = training end
    local at40 = milestoneText(road.at40, 40, road.at40 and road.at40.label or 'riding and dual spec', road)
    if at40 then lines[#lines + 1] = at40 end
    local at60 = milestoneText(road.at60, 60, 'epic riding', road)
    if at60 then lines[#lines + 1] = at60 end
    if (road.gatherGold or 0) > 0 then
        local names = {}
        for _, p in ipairs(s and select(2, P.GatherPerHour(s, road.level)) or {}) do names[#names + 1] = p.name end
        lines[#lines + 1] = format('Gathering on the way (%s, picked up while questing): about %s in all, counted in these forecasts.',
            #names > 0 and concat(names, ', ') or 'your gathering professions', V.Money(road.gatherGold))
    end
    if #road.classQuests > 0 then
        local parts = {}
        for _, v in ipairs(road.classQuests) do parts[#parts + 1] = format('%d %s', v.level, v.name ~= '' and v.name or ('spell ' .. v.spell)) end
        lines[#lines + 1] = 'Class quests on the way (each teaches an ability; GF shows the quest when it opens): ' .. concat(parts, ', ') .. '.'
    end
    local ups = {}
    for _, c in ipairs(road.chapters) do
        for _, u in ipairs(c.upgrades or {}) do
            ups[#ups + 1] = format('%s (%s, level %d)', (u:gsub('^Upgrade: ', ''):gsub('%.$', '')), c.zone, c.from)
        end
    end
    if #ups > 0 then
        lines[#lines + 1] = format('Gear upgrades on the way (quest rewards against what you wear now, next %d levels): %s%s.', GEAR_HORIZON,
            concat(ups, '; ', 1, min(#ups, 6)), #ups > 6 and format('; and %d more', #ups - 6) or '')
    end
    local picks = {}
    for _, c in ipairs(road.chapters) do
        for _, name in ipairs(c.flights or {}) do picks[#picks + 1] = format('%s (%s)', name, c.zone) end
    end
    if #picks > 0 then
        lines[#lines + 1] = format('Flight paths to pick up on the way (learn each one when you pass by): %s%s.',
            concat(picks, ', ', 1, min(#picks, 12)), #picks > 12 and format(' and %d more', #picks - 12) or '')
    end
    local professions = s and professionLines(s, road.level) or {}
    if #professions > 0 then
        lines[#lines + 1] = 'Professions on the way (craft at stops, gather on the route):'
        for _, line in ipairs(professions) do lines[#lines + 1] = line end
    end
    lines[#lines + 1] = format('About %s of play to 60, rings in the Band\'s order.', hours(road.seconds))
    return lines
end

-- ---------------------------------------------------------------- in the guide
local function roadKey(s)
    local done = 0
    for _ in pairs(s.completed or {}) do done = done + 1 end
    local log = 0
    for _, q in pairs(s.quests or {}) do if type(q) == 'table' and q.inLog then log = log + 1 end end
    -- The Journey and the ring the road starts on change the walk too.
    return format('%s:%s:%s:%d:%d:%d:%d:%s:%s', tostring(s.level), tostring(s.class), tostring(s.faction), done, log,
        floor((num(s.money) or 0) / 100000), P.flightStamp or 0, tostring(E.db and E.db.journey), tostring((startRing(s))))
end
-- What else the road is worked out from: flight paths, prices and pickup spots GF learned. Learning one throws the
-- road away (QuestPlan.lua, AuctionPrices.lua), so a road begun before it is out of date.
local function learnedStamp()
    local starts = 0
    for _ in pairs(E.db and type(E.db.learnedStarts) == 'table' and E.db.learnedStarts or {}) do starts = starts + 1 end
    return format('%d:%d:%d', P.flightStamp or 0, P.priceStamp or 0, starts)
end
-- The road being worked out in slices: {co, key, time, base, stamp, shown}.
local job
local function canSlice()
    return type(debugprofilestop) == 'function' and type(C_Timer) == 'table' and type(C_Timer.After) == 'function'
end
-- Runs the road under way for one slice (sliced) or to its end.
local function resume(sliced)
    slice.start = sliced and debugprofilestop() or nil
    local ok, road = coroutine.resume(job.co)
    slice.start = nil
    return ok, road
end
-- The road under way is finished: keep it unless what it was worked out from changed meanwhile.
local function settle(ok, road)
    local done = job
    job = nil
    if P.road ~= done.base or learnedStamp() ~= done.stamp then return nil end
    if not ok then P.lastError = 'road: ' .. tostring(road) return nil end
    P.road, P.roadKey, P.roadTime, P.roadLastKnown = road, done.key, done.time, road
    return road
end
local function nextSlice(this)
    return function()
        if job ~= this then return end
        local ok, road = resume(true)
        if coroutine.status(this.co) ~= 'dead' then C_Timer.After(0, nextSlice(this)) return end
        settle(ok, road)
        -- The step list showed the road (no trip under way): plan again with the new one.
        if this.shown and ns.ProfessionGuide then ns.ProfessionGuide.dirty = true end
    end
end
-- later: the caller can carry on without the new road (true), or shows it ('shown'). Then, in the game, the road is
-- worked out a slice per frame and the caller gets the road already worked out for this level meanwhile (or none);
-- 'shown' plans again once the new road is ready. Without later the road is worked out now, as before.
function P.RoadFor(s, plan, later)
    local key, now = roadKey(s), E.Time and E.Time() or 0
    if P.road and (P.roadKey == key or P.road.level == s.level and now - (P.roadTime or 0) < ROAD_REFRESH_SECONDS) then return P.road end
    if job and (job.key ~= key or job.base ~= P.road or job.stamp ~= learnedStamp()) then job = nil end
    if later and canSlice() then
        if not job then
            job = {co = coroutine.create(function() return P.Roadmap(s, plan) end), key = key, time = now, base = P.road,
                stamp = learnedStamp()}
            C_Timer.After(0, nextSlice(job))
        end
        job.shown = job.shown or later == 'shown'
        return P.road and P.road.level == s.level and P.road or nil
    end
    if job then
        local road = settle(resume(false))
        if road then return road end
    end
    local ok, road = pcall(P.Roadmap, s, plan)
    if not ok then P.lastError = 'road: ' .. tostring(road) return nil end
    P.road, P.roadKey, P.roadTime, P.roadLastKnown = road, key, now, road
    return road
end
-- The road's next ring: its first ring stretch on another ring than `here` (any ring with `here` nil), or nil. The
-- "Next:" card, the Completionist's Zone complete note (RingPlan.lua R.ZoneNote) and the Gathering trip's next zone
-- (GatheringTrips.lua) all read it, so they always name the same ring. `later` as for P.RoadFor.
function P.RoadNextRing(s, plan, here, later)
    local road = P.RoadFor(s, plan, later)
    return P.RoadNextRingIn(road, here), road
end
-- The next ring on a given road. P.roadLastKnown is the last road worked out this session, whatever its level or key:
-- kept when a flight path, a pickup spot or a price throws P.road away (live-audit 30, GatheringTrips.lua).
function P.RoadNextRingIn(road, here)
    for _, c in ipairs(road and road.chapters or {}) do
        if c.kind == 'zone' and c.mapID and c.mapID ~= here then return c end
    end
end
-- The first dungeon on the road that is due at this level (not outleveled), or nil.
local function dueNow(road, level)
    for _, c in ipairs(road and road.chapters or {}) do
        if c.kind == 'dungeon' and (c.due or c.from) <= level and (num(c.hi) or MAX_LEVEL) >= level then return c end
    end
end
-- Something to accept, do or hand in on the map the character stands on: those come first, and the preview is for
-- when the quests nearby have run out (a new troll with Gornek 20 yards away was sent to Thrall in Orgrimmar).
local function questStepsHere(out, s)
    local here = s.position and s.position.mapID
    for _, row in ipairs(here and out or {}) do
        local d = row.destination
        if row.quest and (row.kind == 'accept' or row.kind == 'objective' or row.kind == 'turnin')
            and type(d) == 'table' and d.mapID == here then return true end
    end
    return false
end
-- The "Next:" card (live-audit 11, owner's Q5): only when the plan has no trip at all, so nothing to take anywhere at
-- the player's level. It names the road's next ring and the level its quests open at, and points to that ring's Hub
-- nearest the player: "Nothing to take at your level. Next: The Barrens, quests open at level 21. Until then: kill mobs
-- at your level, or run Wailing Caverns (due)." While a ring has work there is no preview (ADR 0001). When a
-- Completionist's Zone complete note would show too, the card takes its place (owner, 2026-12-13: "card instead").
function P.LookAhead(plan, s, out, at)
    -- During a trip the road isn't shown, so the step list never waits for it (it is still worked out, for its page).
    local nextUp, road = P.RoadNextRing(s, plan, nil, plan.blocks and plan.blocks[1] and true or 'shown')
    plan.road, plan.nextUp = road, nextUp
    if not nextUp then return end
    if plan.blocks and plan.blocks[1] then return end
    if P.Dismissed('gf-plan:road') then return end
    if questStepsHere(out, s) then return end
    -- A Completionist's Zone complete note would say the same: the card shows in its place (owner, 2026-12-13).
    for i, row in ipairs(out) do
        if row.zoneComplete then
            table.remove(out, i)
            at = i
            break
        end
    end
    local due = dueNow(road, num(s.level) or 1)
    table.insert(out, at or (#out + 1), {id = 'gf-plan:road', kind = 'information', category = 'Questing',
        title = 'Next: ' .. tostring(nextUp.zone),
        body = format('Nothing to take at your level. Next: %s, quests open at level %d. Until then: kill mobs at your level%s.',
            tostring(nextUp.zone), nextUp.from, due and (', or run ' .. due.zone .. ' (due)') or ''),
        destination = P.Spot(nextUp.hub, tostring(nextUp.zone)),
        planRoad = true, questStep = false})
end

-- "Show the road to 60" as sections for GF's window (Main.lua, GF_PAGES): the stretches first, then each further line
-- under the label before its first colon ("Class training on the way: ..."); indented lines stay with the line above.
function P.RoadSections()
    local s = E.state
    local function only(text) return {{title = 'Road to 60', lines = {text}, printed = {text}}} end
    if type(s) ~= 'table' then return only('No character state yet. Open the Grinding Forever window once, then try again.') end
    local road = P.RoadFor(s, P.last)
    if not road then return only('The road to 60 could not be planned: ' .. tostring(P.lastError)) end
    local lines = P.RoadLines(road, false, s)
    local sections = {}
    local current
    for i, line in ipairs(lines) do
        local indented = line:find('^  ') ~= nil
        if i == 1 then
            current = {title = road.level >= MAX_LEVEL and 'Road to 60' or format('Road to 60 from level %d', road.level), lines = {}, printed = {line}}
            if road.level >= MAX_LEVEL then current.lines[1] = line end
            sections[1] = current
        elseif indented and current then
            current.printed[#current.printed + 1] = line
            current.lines[#current.lines + 1] = line
        else
            local label, rest = line:match('^([^:]+):%s*(.*)$')
            local level = label and label:match('^Level (%d+)$')
            if not label then label, rest = line:find('^About ') and 'Time to 60' or 'More', line
            elseif label == 'Untrained now' then label, rest = 'Class training', line
            elseif level then label = 'Gold at level ' .. level
            else
                -- "Gear upgrades on the way (quest rewards ...)": the short heading, the note in brackets as the first line.
                local note = label:match('%((.-)%)')
                label = label:gsub('%s*%b()', '')
                if note then rest = note:gsub('^%l', string.upper) .. '.' .. (rest ~= '' and ('\n' .. rest) or '') end
            end
            current = {title = label, lines = {rest ~= '' and rest or nil}, printed = {line}}
            sections[#sections + 1] = current
        end
    end
    return sections
end
-- Shows the road as a page in GF's window; prints it only when there is no window (offline tests).
function P.RoadReport()
    local sections = P.RoadSections()
    local pages = ns.GFPages
    if pages and pages.Show and pages.Show('road', sections) then return end
    if not ns.Print then return end
    for _, sec in ipairs(sections) do
        for _, line in ipairs(sec.printed) do ns.Print(line) end
    end
end
