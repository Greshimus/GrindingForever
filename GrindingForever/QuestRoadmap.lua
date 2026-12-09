-- Road to 60: the long view for any character. From the current level to 60 it plans where to quest next
-- (zone by zone, by value per minute), which dungeons fit as trips, what class training costs on the way,
-- and whether the gold milestones at 40 and 60 will be met. It uses only GF's offline data (quests, quest
-- givers, rewards, class training, travel), so it works for a new character before anything has been seen.
local _, ns = ...
local P, E, V, D = ns.QuestPlan, ns.Forever, ns.QuestValue, ns.PlanData
if not (P and E and V and D and P.FactsSeconds and D.levelXP) then return end

local call, public = E.Call, E.Public
local floor, min, max, abs = math.floor, math.min, math.max, math.abs
local format, concat, sort = string.format, table.concat, table.sort

local MAX_LEVEL = 60
local HARDER, EASIER = 2, 5            -- quest levels planned around the character's level
local QUEST_OVERHEAD = 90              -- seconds per quest: accept, hand in, walk between camps
local ZONE_MIN_QUESTS = 5             -- a zone visit worth making; fewer only when nothing bigger is left
local STAY_SHARE = 0.5                 -- keep questing in the current zone while it is worth this share of the best
local ZONE_CHANGE_SECONDS = 600       -- moving to another zone: flights, finding the camps, settling in
local TRAINING_LOOKBACK = 9           -- untrained ranks older than this many levels are taken as deliberate skips
local HUB_YARDS = 750
local DUNGEON_MINUTES, PICKUP_MINUTES, GROUP_MINUTES = 50, 10, 15 -- the run, pickups, finding a group
local RUN_KILLS, GROUP_SHARE = 120, 0.56 -- dungeon trash per run; elite XP (x2) shared by five with the group bonus (x1.4)
local ROAD_CROSS_SEA = 3 -- a zone across the sea must be this much better per minute
local DUNGEON_PREFERENCE = 1.0         -- a dungeon trip wins when worth at least this share of the best zone per minute
local MAX_CHAPTERS, MAX_DROP_KILLS = 80, 53
-- Working the whole road out takes 150-500 ms (perf capture, Gresh-Feralheart, 2026-12-08): too long for one frame.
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

-- Every quest this character could still do from here to 60 (not done, not in the log, allowed for them).
local function universe(s, dungeonQuests)
    local data = ns.ForeverQuestData
    local list, byId = {}, {}
    if not (data and data.quests) then return list, byId end
    local lowest = (num(s.level) or 1) - EASIER
    for id, q in pairs(data.quests) do
        pause()
        local kind = q.type or 0
        local level = num(q.level) or num(q.min_level)
        local live = s.quests and s.quests[id]
        if level and level >= lowest and level <= MAX_LEVEL + HARDER and (kind == 0 or kind == 81 or kind == 84)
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
local function questValue(rec, st, s)
    local need = max(1, D.levelXP[st.level] or 1) * st.scale
    local goldShare = min(1, questGold(rec, st.level) / max(1, st.level * st.level * 20))
    return questGear(rec, st, s) + 2.4 * questXP(rec, st.level) / need + 0.4 * st.weight * goldShare
end
local function available(rec, st, s)
    return not st.done[rec.id] and rec.min <= st.level + 1 and rec.level <= st.level + HARDER and rec.level >= st.level - EASIER
        and unlocked(rec, s, st.done)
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

-- Zones with quests for the current level, each scored by value per minute including the trip there
-- (to its most valuable quest giver; the zone's hub is worked out only for the zone chosen).
local function zoneOptions(st, s, list)
    local zones, order = {}, {}
    while list[st.low] and list[st.low].level < st.level - EASIER do st.low = st.low + 1 end
    for i = st.low, #list do
        pause()
        local rec = list[i]
        if rec.level > st.level + HARDER then break end
        if not rec.dungeon and available(rec, st, s) then
            local z = zones[rec.zone]
            if not z then
                z = {mapID = rec.zone, count = 0, value = 0, seconds = 0}
                zones[rec.zone] = z
                order[#order + 1] = z
            end
            local v = questValue(rec, st, s)
            z.count, z.value, z.seconds = z.count + 1, z.value + v, z.seconds + rec.work
            if not z.bestValue or v > z.bestValue then z.bestValue, z.point = v, rec.point end
        end
    end
    local out = {}
    for _, z in ipairs(order) do
        pause()
        local travel = 0
        if st.pos then travel = P.TravelSeconds(st.pos, z.point, st.speed, s.faction, st.flights) end
        if travel and z.mapID ~= st.zone then travel = travel + ZONE_CHANGE_SECONDS end
        if travel then
            z.travel = travel
            z.score = z.value / max(1, (z.seconds + travel) / 60)
            -- Like trips, the road finishes this continent unless the other side is clearly better (Stage 2: crossings
            -- sit at chapter boundaries, not back and forth).
            local here, there = st.pos and P.World(st.pos), P.World(z.point)
            if here and there and here[1] ~= there[1] then z.score = z.score / ROAD_CROSS_SEA end
            out[#out + 1] = z
        end
    end
    sort(out, function(a, b) return a.score > b.score end)
    return out
end
local function dungeonOption(st, s, byId, facts)
    local best
    for name, d in pairs(facts) do
        if not st.dungeonsDone[name] and d.lo and d.hi and st.level >= d.lo and st.level <= d.hi then
            local option = {name = name, d = d, recs = {}, value = 0}
            for _, q in ipairs(type(d.quests) == 'table' and d.quests or {}) do
                local id = type(q) == 'table' and num(q.id) or num(q)
                local rec = id and byId[id]
                if rec and not st.done[id] and rec.min <= st.level + 1 and unlocked(rec, s, st.done) then
                    option.recs[#option.recs + 1] = rec
                    option.value = option.value + questValue(rec, st, s)
                end
            end
            if #option.recs > 0 then
                option.runXP = RUN_KILLS * killXP(st.level) * GROUP_SHARE
                option.value = option.value + 2.4 * option.runXP / max(1, (D.levelXP[st.level] or 1) * st.scale)
                local travel = type(d.entrance) == 'table' and st.pos and P.TravelSeconds(st.pos, d.entrance, st.speed, s.faction, st.flights) or 600
                option.minutes = DUNGEON_MINUTES + PICKUP_MINUTES + GROUP_MINUTES + travel / 60
                option.score = option.value / option.minutes
                if not best or option.score > best.score then best = option end
            end
        end
    end
    return best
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
local function doZone(st, s, byZone, z)
    local c = newChapter('zone', st, {mapID = z.mapID, zone = P.ZoneName({mapID = z.mapID})})
    c.seconds = z.travel or 0
    local here, doneHere = byZone[z.mapID] or {}, {}
    for _ = 1, 6 do
        local any = false
        for _, rec in ipairs(here) do
            if available(rec, st, s) then
                complete(st, rec, c, s)
                doneHere[#doneHere + 1] = rec
                any = true
            end
        end
        if not any or st.level >= MAX_LEVEL then break end
    end
    c.hub = hubOf(doneHere) or z.point
    st.pos, st.zone = c.hub or st.pos, z.mapID
    pickUpFlights(st, s, z.mapID, c, c.hub)
    return c
end
local function doDungeon(st, option)
    local c = newChapter('dungeon', st, {zone = option.name, lo = option.d.lo, hi = option.d.hi, entrance = option.d.entrance})
    for _, rec in ipairs(option.recs) do complete(st, rec, c) end
    c.xp = c.xp + option.runXP
    levelUp(st, option.runXP)
    c.seconds = option.minutes * 60
    st.dungeonsDone[option.name] = true
    if type(option.d.entrance) == 'table' then st.pos = option.d.entrance end
    st.zone = nil
    return c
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
    local st = {level = level, into = 0, scale = 1, gold = num(s.money) or 0, done = {}, dungeonsDone = {}, reached = {},
        speed = P.RunSpeed(s), pos = s.position, zone = s.position and s.position.mapID, weight = plan and plan.pace and plan.pace.weight or 1,
        flights = {}, gearUntil = level + GEAR_HORIZON}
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
        st.zone = plan.blocks[#plan.blocks].mapID or st.zone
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
    local byZone = {}
    for _, rec in ipairs(list) do
        if not rec.dungeon then
            local bucket = byZone[rec.zone] or {}
            byZone[rec.zone] = bucket
            bucket[#bucket + 1] = rec
        end
    end
    st.low = 1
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
    while st.level < MAX_LEVEL and #road.chapters < MAX_CHAPTERS do
        pause()
        local zones = zoneOptions(st, s, list)
        -- Stay where you are while it still has quests worth half the best elsewhere (chains continue there); otherwise
        -- go where a visit is worth making.
        local zone, here = zones[1], nil
        for _, z in ipairs(zones) do if z.mapID == st.zone then here = z break end end
        if here and here.count >= 2 and (zone.count < ZONE_MIN_QUESTS or here.score >= zone.score * STAY_SHARE) then zone = here
        elseif zone and zone.count < ZONE_MIN_QUESTS then
            for _, z in ipairs(zones) do if z.count >= ZONE_MIN_QUESTS then zone = z break end end
        end
        local dungeon = dungeonOption(st, s, byId, facts)
        local c
        -- Dungeons are trips between questing stretches, never two in a row while quests remain.
        if dungeon and (not zone or st.lastKind ~= 'dungeon' and dungeon.score >= zone.score * DUNGEON_PREFERENCE) then c = doDungeon(st, dungeon)
        elseif zone then c = doZone(st, s, byZone, zone)
        else c = doGrind(st) end
        local gathered = gatherOnTheWay(s, c, road)
        c.gold, st.gold = c.gold + gathered, st.gold + gathered
        c.to = st.level
        st.lastKind = c.kind
        road.chapters[#road.chapters + 1] = c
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
    -- Merge neighbouring chapters in the same zone.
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
local function questTitle(id)
    local q = ns.ForeverQuestData and ns.ForeverQuestData.quests and ns.ForeverQuestData.quests[id]
    return q and q.title or ('Quest ' .. id)
end
function P.ChapterText(c)
    if c.kind == 'log' then
        return format('%s your quest log (%d steps in %s and more), about %s', levels(c), c.quests, c.zone, hours(c.seconds))
    elseif c.kind == 'dungeon' then
        return format('%s %s (dungeon, group, your choice: GF reminds you when it is a good time): %d %s, about %s', levels(c), c.zone, c.quests,
            c.quests == 1 and 'quest' or 'quests', hours(c.seconds))
    elseif c.kind == 'grind' then
        return format('%s no quests left for these levels: kill mobs at your level or run dungeons, about %s', levels(c), hours(c.seconds))
    end
    local where = CITY_MAPS[c.mapID] and (c.zone .. ' (quests picked up in the city, done around the world)') or c.zone
    local pick = c.cityPickups and #c.cityPickups.ids > 0 and c.cityPickups
    return format('%s %s: %d quests, about %s, +%s XP, %s%s%s', levels(c), where, c.quests, hours(c.seconds), P.Thousands(c.xp), money(c.gold),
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
        if D.professionPace and D.professionPace[name] and type(skill) == 'table' and num(skill.rank) then names[#names + 1] = name end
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
        if not short and i >= 40 and i < #road.chapters then lines[#lines + 1] = format('  ...and %d more stretches.', #road.chapters - i) break end
    end
    if short then
        lines[#lines + 1] = format('  About %s of play to 60 at your pace; "Show the road to 60" on GF\'s options page shows the whole route, training and gold.', hours(road.seconds))
        return lines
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
    lines[#lines + 1] = format('About %s of play to 60 at your pace (%g s per kill, quests by value per minute).', hours(road.seconds), P.KillSeconds())
    return lines
end

-- ---------------------------------------------------------------- in the guide
local function roadKey(s)
    local done = 0
    for _ in pairs(s.completed or {}) do done = done + 1 end
    local log = 0
    for _, q in pairs(s.quests or {}) do if type(q) == 'table' and q.inLog then log = log + 1 end end
    return format('%s:%s:%s:%d:%d:%d:%d', tostring(s.level), tostring(s.class), tostring(s.faction), done, log, floor((num(s.money) or 0) / 100000), P.flightStamp or 0)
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
    P.road, P.roadKey, P.roadTime = road, done.key, done.time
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
    P.road, P.roadKey, P.roadTime = road, key, now
    return road
end
-- The next stretch the guide points to: never a dungeon (GF only reminds; running one is the player's choice).
local function firstAhead(road)
    for _, c in ipairs(road and road.chapters or {}) do
        if c.kind ~= 'log' and c.kind ~= 'dungeon' then return c end
    end
end
local function aheadText(c)
    if c.kind == 'dungeon' then return format('%s (dungeon, group) for levels %d-%d', c.zone, c.lo or c.from, c.hi or c.to) end
    if c.kind == 'grind' then return 'no quests left nearby for your level: kill mobs at your level or run a dungeon' end
    if CITY_MAPS[c.mapID] then return format('%s: %d quests picked up in the city for levels %s', c.zone, c.quests, levels(c)) end
    local pick = c.cityPickups and #c.cityPickups.ids > 0 and c.cityPickups
    return format('%s %s: %d quests%s%s', levels(c), c.zone, c.quests,
        pick and format(' (pick up %d of them in %s first)', #pick.ids, P.ZoneName({mapID = pick.city})) or '', P.CrossText(c, '; '))
end
-- Quests the character can take at this level, in the list's order.
local function takeableNow(ids, level)
    local out = {}
    for _, id in ipairs(ids or {}) do
        local q = ns.ForeverQuestData and ns.ForeverQuestData.quests and ns.ForeverQuestData.quests[id]
        if not q or (num(q.min_level) or 1) <= level then out[#out + 1] = id end
    end
    return out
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
-- After the current trips (or when there are none), the next stretch of the road.
function P.LookAhead(plan, s, out, at)
    -- During a trip the road isn't shown, so the step list never waits for it (it is still worked out, for its page).
    local road = P.RoadFor(s, plan, plan.blocks and plan.blocks[1] and true or 'shown')
    local nextUp = firstAhead(road)
    plan.road, plan.nextUp = road, nextUp
    if not nextUp then return end
    -- While there is a trip, the step list never previews where to quest next: the next zone simply arrives when this
    -- one is done (owner, 2026-12-04; zone-rings ticket 10). "Show the road to 60" on the options page still shows it.
    if plan.blocks and plan.blocks[1] then return end
    if P.Dismissed('gf-plan:road') then return end
    if questStepsHere(out, s) then return end
    -- Quests to pick up in a capital first: the step points there before the zone. Only quests the character can take
    -- now are named; the stretch's later quests (Hidden Enemies at level 9) wait for their level.
    local level = num(s.level) or 1
    local pickIDs = takeableNow(nextUp.cityPickups and nextUp.cityPickups.ids, level)
    local pick = #pickIDs > 0 and setmetatable({ids = pickIDs}, {__index = nextUp.cityPickups}) or nil
    local shown = setmetatable({cityPickups = pick or false}, {__index = nextUp})
    local dest = pick and pick.point or nextUp.hub or nextUp.entrance
    local titles, first = {}, {}
    for i, id in ipairs(takeableNow(nextUp.ids, level)) do if i <= 5 then titles[#titles + 1] = questTitle(id) end end
    for i, id in ipairs(pickIDs) do if i <= 5 then first[#first + 1] = questTitle(id) end end
    table.insert(out, at or (#out + 1), {id = 'gf-plan:road', kind = 'information', category = 'Questing',
        title = nextUp.kind == 'dungeon' and ('Next: ' .. nextUp.zone) or ('Next: quest in ' .. tostring(nextUp.zone)),
        body = format('Road to 60: %s, about %s.%s%s%s', aheadText(shown), hours(nextUp.seconds),
            #first > 0 and format('\nFirst pick up in %s: %s.', P.ZoneName({mapID = pick.city}), concat(first, ', ')) or '',
            #titles > 0 and ('\nPick up: ' .. concat(titles, ', ') .. '.') or '',
            nextUp.upgrades and nextUp.upgrades[1] and ('\n' .. nextUp.upgrades[1]) or ''),
        destination = P.Spot(dest, tostring(nextUp.zone)),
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
