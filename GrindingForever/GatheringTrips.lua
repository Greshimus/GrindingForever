-- Gathering trips (farm routes ticket 13; owner's readback 2026-12-07): at a Hub of a Zone ring, when Herbalism or Mining
-- is too low for the nodes of the ring's zone or of the next zone on the road to 60, GF leaves the ring for one of its own
-- Farm routes. The step list shows it as a section of its own, "Gathering trip · <route>", with the goal and progress
-- ("Herbalism 72/100") and ordinary rows: a trainer when the goal is past the skill's cap, go to the route, gather around
-- it, back to the ring's Hub nearest the route. Afterwards the plan rejoins the ring at the nearest Hub.
-- - Too low: the skill can't gather 3 of every 4 of that zone's herb (ore) nodes (GF's own node positions). The goal is
--   the skill that can, capped by the rank the character's level allows; worth a trip only MIN_GAP points or more.
-- - Urgent: the zone the player is in already needs it. A skipped trip (any of its rows dismissed) is offered again only
--   on another Zone ring, or in the same zone once it became urgent there.
-- - Route: among the herb (ore) Farm routes on the player's continent whose mobs are not above the character, the one
--   reaching the goal soonest: skill-ups each lap from nodes still orange (one) or yellow (half), plus the ride from the
--   Hub and back.
-- - One trip at a time, for the profession furthest behind. A bag trip, a Class trip and a live Holiday go ahead of it
--   (a due dungeon makes no trip, zone-rings 31) (its rows sit just before the ring's own); it never starts while a Holiday runs.
-- - Skinning gets no trip (skinning what the ring's kills give keeps it in step with the level).
-- Crafting needs (farm routes ticket 14; owner's readback 2026-12-07): a recipe the player ticked to track themself
-- (never one GF tracks for its own crafting steps) whose supplies are short in the bags calls a trip too, for any
-- supply a Farm route gives: herbs (Herbalism), ore and stone (Mining), leather (Skinning), fish (Fishing, School
-- circuits), cloth and other mob drops (anyone). Bars count as the ore a known Smelting recipe makes them from. The
-- goal adds those supplies, plus what the crafting professions' next crafts on GF's leveling path need (QuestGathering's
-- plan; only on a trip that happens anyway). One trip, one route: every need that route gives joins it, the rest wait
-- for the next trip. The route finishes the whole goal soonest, counting the ride from the Hub and back.
-- Behind pace (crafting plan ticket 07; owner's grilling 2026-12-08): a crafting profession behind its Profession pace
-- calls the trip for its next path reagents too (G.BehindNeeds); reagents no route serves get one note (G.NoteRows).
-- When and where (farm routes ticket 20; owner's decisions 2026-12-09, after a trip sent an Arathi player to Duskwood):
-- - A trip starts only at a Hub of the ring under way, as a round wraps up there; never at another ring's Hub passed on
--   the way (a flight path).
-- - Its route starts within RIDE_YARDS (about two minutes mounted) of the Hub or of the round's last Stop. A supplies
--   trip takes the most wanted items per hour counting the ride; what the route lacks waits for a later trip.
-- - Beyond what the player tracks, it asks for about SESSION_SECONDS of farming (one Crafting session), not the whole
--   way to pace.
-- - A trip not taken (its route not reached) is dropped once the player is on another ring; a fresh one comes at the
--   next break. So is a saved one whose route starts beyond RIDE_YARDS of its ring's zone, wherever the player stands
--   (live-audit 12).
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
local ARRIVE_YARDS, BASE_CAP = 150, 75
local SKILL_LINE = {Herbalism = 182, Mining = 186}
-- Farm-routes 20 (owner, 2026-12-09): a route starts within RIDE_YARDS of where the round ends (about two minutes
-- mounted: from NW Arathi by Thoradin's Wall over into Hillsbrad); beyond what the player tracks, a trip asks for about
-- SESSION_SECONDS of farming on its route.
local RIDE_YARDS, SESSION_SECONDS = 1400, 1800
-- A wanted item a tenth or less of what is missing is a small part (MINOR_SHARE); it joins a route only at
-- MINOR_PER_LAP or more a lap (live-audit 27).
local MINOR_SHARE, MINOR_PER_LAP = 10, 1
G.RIDE_YARDS, G.SESSION_SECONDS = RIDE_YARDS, SESSION_SECONDS
local RANK_NAME = {[150] = 'Journeyman', [225] = 'Expert', [300] = 'Artisan'}
-- The trainers who teach Artisan (300): the Superior Herbalists and Pikkle in Gadgetzan. Junior and Apprentice trainers
-- teach up to Journeyman (150), the others up to Expert (225).
local ARTISAN = {Pikkle = true}
local ID = 'gf-plan:gathering:'
local STEPS = {'train', 'go', 'gather', 'back'}
local NONE = {}
-- Supplies: a route counts an item only from SUPPLY_SPAWNS of its spawns on the loop (FarmRouteCards' pick_spawns).
local SUPPLY_SPAWNS = 5
-- Leather and scales that come from skinning (the Farm route builder's SKINNING list, private tools/build_farm.py).
local SKINNED = {[2318] = true, [2319] = true, [2934] = true, [4234] = true, [4304] = true, [8167] = true, [8170] = true,
    [20498] = true, [20500] = true, [20501] = true}
local VERB = {herb = 'Gather', ore = 'Gather', school = 'Fish'}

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
-- A plan built in slices may stop here for this frame (PlanSlices.lua, live-audit 30): the route search reads every
-- nearby zone's cards, tens of ms on a fresh Hub.
local function pause() local f = E.PlanPause if f then f() end end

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

-- The next zone: the Road to 60's next ring after this one (QuestRoadmap.lua P.RoadNextRing). The road walks the rings
-- in the Band's order (live-audit 05's next-ring rule, live-audit 11), so this is where GF sends the player next.
-- The road is never worked out at once here (live-audit 30): asked for at a Hub after a Petal's hand-ins, with its key
-- changed and two minutes gone, it froze the game for over a second (capture B, 2026-12-14). The road already known
-- (out of date, or worked out before a level-up or a flight path) answers now, and a new one is worked out a slice per
-- frame; GF plans again once it is ready. Only the session's first road (the plan at login) is still worked out at once.
local function nextZone(s, here)
    if not P.RoadNextRing then return nil end
    if not P.roadLastKnown then
        local c = P.RoadNextRing(s, P.last, here)
        return c and c.mapID
    end
    local c, road = P.RoadNextRing(s, P.last, here, 'shown')
    if not road then c = P.RoadNextRingIn(P.roadLastKnown, here) end
    return c and c.mapID
end
G.NextZone = nextZone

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
    local after, asked
    local best
    for _, kind in ipairs(ORDER) do
        local rank, cap = rankOf(s, kind)
        -- The next zone only matters with a gathering profession (the road is not asked for without one).
        if rank and not asked then asked, after = true, nextZone(s, here) end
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
-- Where a route's loop starts nearest one of the spots `refs`, from its packed geometry: the point, its distance and
-- that spot; nil when it can't be read.
local function entry(route, refs)
    local runtime = GrindingForeverRouteRuntime
    if not (runtime and runtime.ResolveRoute) then return nil end
    local was = runtime.GetActiveZoneID and runtime.GetActiveZoneID()
    local ok, points = pcall(runtime.ResolveRoute, route.zone_id, route.route_id)
    if was and was ~= route.zone_id then pcall(runtime.ActivateZone, was)
    elseif not was and runtime.ClearActiveZone then runtime.ClearActiveZone() end
    if not (ok and type(points) == 'table' and points[1]) then return nil end
    local best, bestD, bestRef
    for _, p in ipairs(points) do
        local at = spot(route.zone_id, p[1], p[2])
        for _, r in ipairs(refs) do
            local d = yards(r, at)
            if d and (not bestD or d < bestD) then best, bestD, bestRef = at, d, r end
        end
    end
    return best, bestD, bestRef
end
-- A skill trip: the most skill, then the player's tracked supplies, the other short ones, those riding along, the
-- soonest. A supplies trip (farm-routes 20): the player's tracked supplies, then the most items per hour counting the
-- ride, never "covers every item" (what a route lacks waits for a later trip).
local function better(a, b)
    if a.reach ~= b.reach then return a.reach > b.reach end
    if a.mine ~= b.mine then return a.mine > b.mine end
    if a.rate and b.rate and a.rate ~= b.rate then return a.rate > b.rate end
    if a.tracked ~= b.tracked then return a.tracked > b.tracked end
    if a.covered ~= b.covered then return a.covered > b.covered end
    if a.seconds ~= b.seconds then return a.seconds < b.seconds end
    if a.zone ~= b.zone then return a.zone < b.zone end
    return a.route < b.route
end

-- ---------------------------------------------------------------- supplies (ticket 14)
-- What the bags and the bank hold (live-audit 27, owner 2026-12-16: bank items count). GetItemCount's second argument
-- adds the bank, as Main.lua's own owned-count does on Forever.
local function count(id)
    local f = C_Item and C_Item.GetItemCount or GetItemCount
    local ok, n = pcall(f, id, true)
    return ok and tonumber(n) or 0
end
local function cardsData()
    local c = GrindingForeverFarmCards
    return type(c) == 'table' and type(c.cards) == 'table' and c or nil
end
local function routed(item)
    local c = cardsData()
    return c and type(c.zones) == 'table' and c.zones[item] ~= nil
end
function G.ItemName(item)
    local c = cardsData()
    local named = c and c.names and c.names[item]
    if named then return named end
    local f = C_Item and C_Item.GetItemInfo or GetItemInfo
    local ok, got = pcall(f, item)
    return ok and type(got) == 'string' and got or ('item ' .. item)
end
-- The profession snapshot (QuestGathering's Runtime: skills, known recipes with reagents).
local function snapshot()
    local Q = ns.QuestGathering
    local rt = type(Q) == 'table' and Q.Runtime
    if not (rt and rt.Snapshot) then return nil end
    local ok, snap = pcall(rt.Snapshot)
    return ok and type(snap) == 'table' and snap or nil
end
-- Ticked by the player: the game says tracked, and it isn't one GF ticked for its own crafting step (Main.lua's
-- autoTrackedRecipes).
local function playerTracked(id)
    local t = C_TradeSkillUI
    if not (t and type(t.IsRecipeTracked) == 'function') then return false end
    local ok, v = pcall(t.IsRecipeTracked, id, false)
    local mine = type(E.db) == 'table' and type(E.db.autoTrackedRecipes) == 'table' and E.db.autoTrackedRecipes[id]
    return ok and v == true and not mine
end
-- What the player's tracked recipes call for, one craft each, in items a Farm route gives: {item = amount}, and the
-- recipes ({id = true}). A reagent without a route (a bar) counts as the input of a known one-reagent recipe making it
-- (Smelting), for the bars still short. `only`: look at these recipes alone (a trip under way).
function G.Tracked(snap, only)
    local need, recipes = {}, {}
    if not snap then return need, recipes end
    local makes = {}
    for _, r in ipairs(snap.recipes or NONE) do
        local out = tonumber(r.output) or 0
        if r.known and r.product and type(r.reagents) == 'table' and out > 0 and not makes[r.product] then
            local n, input, q = 0, nil, nil
            for id, a in pairs(r.reagents) do n, input, q = n + 1, id, a end
            if n == 1 then makes[r.product] = {input = input, q = q, out = out} end
        end
    end
    for _, r in ipairs(snap.recipes or NONE) do
        if r.known and r.id and type(r.reagents) == 'table' and (not only or only[r.id]) and playerTracked(r.id) then
            recipes[r.id] = true
            for id, a in pairs(r.reagents) do
                if routed(id) then
                    need[id] = (need[id] or 0) + a
                else
                    local m, short = makes[id], a - count(id)
                    if m and short > 0 and routed(m.input) then need[m.input] = (need[m.input] or 0) + ceil(short / m.out) * m.q end
                end
            end
        end
    end
    return need, recipes
end
-- What the crafting professions' next crafts on GF's leveling path use, for the items still short there and given by a
-- Farm route (QuestGathering.Plan: one bounded batch per profession, against the bags): {item = amount}.
function G.PathNeeds(snap)
    local Q = ns.QuestGathering
    if not (snap and type(Q) == 'table' and Q.Plan) then return {} end
    local copy, bags = {}, {}
    for k, v in pairs(snap) do copy[k] = v end
    for k, v in pairs(snap.inventory or NONE) do bags[k] = v end
    copy.inventory = bags
    local ok, plan = pcall(Q.Plan, copy)
    local out = {}
    if not (ok and type(plan) == 'table') then return out end
    for id, n in pairs(plan.needs or NONE) do
        local used = plan.materials and tonumber(plan.materials[id])
        if type(n) == 'table' and (n.missing or 0) > 0 and used and routed(id) then out[id] = used end
    end
    return out
end
-- The supplies wanted now, sorted by item: {item, tracked = amount, path = amount, missing, short = calls the trip}.
-- A tracked supply still short calls it; so does a behind-pace profession's reagent still short (`calling`).
local function wantedList(tracked, path, calling)
    local list = {}
    local seen = {}
    calling = calling or NONE
    for id in pairs(tracked) do seen[id] = true end
    for id in pairs(path) do seen[id] = true end
    for id in pairs(seen) do
        local t, p, have = tracked[id] or 0, path[id] or 0, count(id)
        if t + p > have then
            list[#list + 1] = {item = id, tracked = t, path = p, missing = t + p - have, have = have,
                short = t > have or (calling[id] or 0) > have}
        end
    end
    sort(list, function(a, b) return a.item < b.item end)
    -- A small part of the need (a tenth of what is missing or less, beside other items) never picks the route: it calls
    -- no trip and joins one only where it drops well (live-audit 27, owner 2026-12-16: 2 Mageweave Cloth beside 33 Silk
    -- Cloth pulled a whole trip to Mannoroc Coven).
    if list[2] then
        local total = 0
        for _, w in ipairs(list) do total = total + w.missing end
        for _, w in ipairs(list) do
            if w.missing * MINOR_SHARE <= total then w.minor, w.short = true, false end
        end
    end
    return list
end
G.Wanted = wantedList
-- The skinning skill a route's mobs need (Classic: 1 to level 10, then (level - 10) * 10 to 20, then level * 5).
local function skinSkill(level)
    if level <= 10 then return 1 end
    if level <= 20 then return (level - 10) * 10 end
    return level * 5
end
local function hasSkill(s, kind, need)
    local rank = rankOf(s, kind)
    return rank ~= nil and rank >= (need or 1)
end
-- Can the character collect this item on this route?
local function collects(s, route, item)
    local herb, ore = skillsOf('Herbalism')[item], skillsOf('Mining')[item]
    if herb then return hasSkill(s, 'Herbalism', herb) end
    if ore then return hasSkill(s, 'Mining', ore) end
    if SKINNED[item] then return hasSkill(s, 'Skinning', skinSkill(route.max_level or 1)) end
    if route.kind == 'school' then return hasSkill(s, 'Fishing') end
    if route.kind == 'herb' then return hasSkill(s, 'Herbalism') end      -- a herb node's byproduct (Swiftthistle)
    if route.kind == 'ore' then return hasSkill(s, 'Mining') end          -- a vein's byproduct (stone, gems)
    return true                                                           -- cloth and other mob drops
end

-- ---------------------------------------------------------------- behind pace (crafting plan ticket 07)
-- A crafting profession (Cooking and First Aid too) 15+ points behind its Profession pace calls the trip for the
-- reagents of its next crafts on GF's leveling path (ProfessionLevelingData), up to its pace and never past a cap the
-- level can't pass, counted against the bags: what the bags hold feeds a Crafting session first. Vendor reagents are
-- Hub errands, never trip goals; an intermediate (a bolt, a bar) counts as what it is made from. A reagent a Farm route
-- gives and the character can collect joins the trip: herbs need Herbalism, ore Mining, leather Skinning, fish Fishing
-- (School circuits); cloth, meat and other mob drops anyone. The rest earn one note on the profession, in the step list.
-- Never the Auction House for skill alone. At each skill the path's recipe is: one whose reagents a route serves, then
-- one the character's own gathering skill serves (a cook who fishes cooks fish), then the fewest reagents per skill point,
-- then the path's own order.
local GATHERING_SKILL = {Herbalism = true, Mining = true, Skinning = true, Fishing = true}
local MAX_WALK = 600
local fishItems
-- The items a School circuit gives (the cards' school lines).
local function fishOf()
    if fishItems then return fishItems end
    local c = cardsData()
    if not c then return NONE end
    fishItems = {}
    for _, text in pairs(c.cards) do
        for line in text:gmatch('[^\n]+') do
            if line:find('^%d+;school;') then
                local yields = line:match('^%d+;school;[^;]*;[^;]*;[^;]*;[^;]*;[^;]*;[^;]*;[^;]*;([^;]*)')
                for entry in tostring(yields or ''):gmatch('[^,]+') do
                    local item = tonumber(entry:match('^(%d+)'))
                    if item then fishItems[item] = true end
                end
            end
        end
    end
    return fishItems
end
-- The gathering profession an item needs, or nil (cloth, meat and other mob drops).
local function gatheredBy(item)
    if skillsOf('Herbalism')[item] then return 'Herbalism' end
    if skillsOf('Mining')[item] then return 'Mining' end
    if SKINNED[item] then return 'Skinning' end
    if fishOf()[item] then return 'Fishing' end
end
-- nil when a Farm route gives the item and the character can collect it; else what stands in the way ('route', or the
-- gathering profession it needs).
local function unserved(s, item)
    if not routed(item) then return 'route' end
    local by = gatheredBy(item)
    if by and not hasSkill(s, by) then return by end
end
-- The recipe that makes an item, for an item no route gives (Bolt of Woolen Cloth, Copper Bar): RecipeSourceFacts.
local makers
local function makerOf(item)
    if not makers then
        makers = {}
        local data = ns.RecipeSourceFacts
        for _, fact in ipairs(data and data.recipes or NONE) do
            local product = tonumber(fact[6])
            if product and not makers[product] then makers[product] = fact[2] end
        end
    end
    return makers[item]
end
-- A recipe's reagents worth a trip: vendor supplies left out, an unrouted intermediate as its own reagents.
local function gatheredReagents(reagents, S)
    local out = {}
    for item, q in pairs(reagents) do
        if not S.SUPPLY[item] then
            local m = not routed(item) and makerOf(item)
            local inputs = m and S.Reagents(m)
            if inputs and next(inputs) then
                for input, q2 in pairs(inputs) do
                    if not S.SUPPLY[input] then out[input] = (out[input] or 0) + q * q2 end
                end
            else
                out[item] = (out[item] or 0) + q
            end
        end
    end
    return out
end
local function pathChance(id, r)
    local p = ns.ProfessionProgression
    local b = p and p.Thresholds and p.Thresholds(id)
    if not b then return 1, 1 end                                         -- no skill bands (bandages): one a point
    local c = p.SkillChance and p.SkillChance(b, r)
    return c or 0, b.skillUps or 1
end
-- The path recipe for this skill: {id, reagents, c, ups}, or nil.
local function choosePath(s, profession, r, S, L)
    local band
    for _, b in ipairs(L.Crafts[profession] or NONE) do if r < b[1] then band = b break end end
    if not band then return nil end
    local teach = ns.ProfessionPathFacts and ns.ProfessionPathFacts.Teach or NONE
    local best, bestKey
    for i = 2, #band do
        local id = band[i]
        local t, reagents = teach[id], S.Reagents(id)
        local c, ups = pathChance(id, r)
        if t and t[2] ~= 'drop' and t[2] ~= 'unknown' and (tonumber(t[3]) or 1) <= max(r, 1) and c > 0
            and reagents and next(reagents) then
            local gathered, served, own = 0, true, true
            for item, q in pairs(gatheredReagents(reagents, S)) do
                gathered = gathered + q
                if unserved(s, item) then served = false end
                if not gatheredBy(item) then own = false end
            end
            local key = {served and 0 or 1, gathered == 0 and 0 or own and 1 or 2, gathered / (c * ups), i}
            local wins = not bestKey
            if bestKey then
                for k = 1, #key do
                    if key[k] ~= bestKey[k] then wins = key[k] < bestKey[k] break end
                end
            end
            if wins then best, bestKey = {id = id, reagents = reagents, c = c, ups = ups}, key end
        end
    end
    return best
end
-- Every reagent the path's crafts from `rank` to `goal` use (vendor supplies left out): {item = amount}, and the first
-- path recipe using each ({item = spellID}, the "why" line's recipe, live-audit 27).
local walkMemo, walkMemoSize = {}, 0
local function walkPath(s, profession, rank, goal, S, L)
    local sig = {profession, rank, goal}
    for kind in pairs(GATHERING_SKILL) do sig[#sig + 1] = kind .. (rankOf(s, kind) and 1 or 0) end
    sort(sig, function(a, b) return tostring(a) < tostring(b) end)
    local key = table.concat(sig, ':')
    if walkMemo[key] then return walkMemo[key][1], walkMemo[key][2] end
    local totals, firsts, r, n, picks = {}, {}, rank, 0, {}
    while r < goal and n < MAX_WALK do
        local whole = floor(r)
        local pick = picks[whole]
        if pick == nil then pick = choosePath(s, profession, whole, S, L) or false; picks[whole] = pick end
        if not pick then break end
        for item, q in pairs(pick.reagents) do
            if not S.SUPPLY[item] then totals[item], firsts[item] = (totals[item] or 0) + q, firsts[item] or pick.id end
        end
        r, n = r + pick.c * pick.ups, n + 1
    end
    walkMemoSize = walkMemoSize + 1
    if walkMemoSize > 32 then walkMemo, walkMemoSize = {}, 1 end
    walkMemo[key] = {totals, firsts}
    return totals, firsts
end
-- What the professions behind pace call the trip for, {item = amount}, and the notes for reagents no route serves:
-- {{profession, behind, items = {item, ...}, why = {item = 'route' | gathering profession}}, ...}; and why each item is
-- asked for: {item = {{profession, rank, pace, recipe = the first path recipe using it}, ...}} (live-audit 27).
function G.BehindNeeds(s)
    local S, L = ns.CraftingSession, ns.ProfessionLevelingData
    local needs, notes, reasons = {}, {}, {}
    if not (type(s) == 'table' and S and S.Reagents and S.SUPPLY and L and L.Crafts and P.BehindProfessions) then
        return needs, notes, reasons
    end
    local level = tonumber(s.level) or 1
    local behind = P.BehindProfessions(s.skills, level)
    local names = {}
    for name in pairs(behind) do if not GATHERING_SKILL[name] and L.Crafts[name] then names[#names + 1] = name end end
    sort(names)
    for _, name in ipairs(names) do
        local rank, cap = rankOf(s, name)
        local pace = rank and P.ProfessionPace(name, level)
        if pace then
            local totals, firsts = walkPath(s, name, rank, min(pace, levelCap(level, cap)), S, L)
            -- An intermediate in the bags (a bolt) is used first; the rest is made from its reagents.
            local wants, recipeOf = {}, {}
            for item, q in pairs(totals) do
                local m = not routed(item) and makerOf(item)
                local inputs = m and S.Reagents(m)
                if inputs and next(inputs) then
                    local short = q - count(item)
                    for input, q2 in pairs(short > 0 and inputs or NONE) do
                        if not S.SUPPLY[input] then
                            wants[input], recipeOf[input] = (wants[input] or 0) + short * q2, recipeOf[input] or firsts[item]
                        end
                    end
                else
                    wants[item], recipeOf[item] = (wants[item] or 0) + q, recipeOf[item] or firsts[item]
                end
            end
            local items, why = {}, {}
            for item, q in pairs(wants) do
                q = ceil(q - 1e-6)
                local stop = unserved(s, item)
                if not stop then
                    needs[item] = (needs[item] or 0) + q
                    reasons[item] = reasons[item] or {}
                    reasons[item][#reasons[item] + 1] = {profession = name, rank = rank, pace = pace, recipe = recipeOf[item]}
                elseif count(item) < q then items[#items + 1] = item; why[item] = stop end
            end
            if items[1] then
                sort(items)
                notes[#notes + 1] = {profession = name, behind = behind[name], items = items, why = why}
            end
        end
    end
    return needs, notes, reasons
end
-- Seconds to collect what one route gives of the wanted items, and what it covers: seconds, short items, items the
-- player tracks, other items, the items with the amount this trip asks of each, and those amounts in all. The trip asks
-- what the player tracks, plus about SESSION_SECONDS of farming of the rest (farm-routes 20, owner's decision 2: a trip
-- GF starts on its own is one Crafting session's worth, not the whole way to pace).
local function supplyTime(route, wanted, s)
    local items, extra, tracked, mine, covered = {}, 0, 0, 0, 0
    for _, w in ipairs(wanted) do
        local y = route.yields[w.item]
        if y and y[1] > 0 and y[2] >= SUPPLY_SPAWNS and collects(s, route, w.item) and not (w.minor and y[1] < MINOR_PER_LAP) then
            items[#items + 1] = w
            extra = extra + (y[3] or 0)
            -- A small part rides along but never counts in the route's ranking (live-audit 27).
            if w.short then tracked = tracked + 1 elseif not w.minor then covered = covered + 1 end
            if not w.minor and (w.tracked or 0) > (w.have or 0) then mine = mine + 1 end
        end
    end
    if not items[1] then return nil end
    local cycle, worst, total, asked = max(route.lap_seconds + extra, route.respawn_seconds), 0, 0, {}
    local minors = {}
    for _, w in ipairs(items) do
        local per, t, have = route.yields[w.item][1], w.tracked or 0, w.have or 0
        if w.minor then
            minors[#minors + 1] = w
        else
            local need = min(w.missing, max(t - have, floor(per * SESSION_SECONDS / cycle), 1))
            asked[#asked + 1] = {item = w.item, tracked = t, path = max(0, min(w.path or 0, have + need - t))}
            worst = max(worst, need * cycle / per)
            total = total + need
        end
    end
    -- A small part asks only what drops while the rest is gathered: it adds no time and no rate.
    for _, w in ipairs(minors) do
        local per, t, have = route.yields[w.item][1], w.tracked or 0, w.have or 0
        local need = min(w.missing, floor(per * worst / cycle))
        if need > 0 then asked[#asked + 1] = {item = w.item, tracked = t, path = max(0, min(w.path or 0, have + need - t))} end
    end
    if not asked[1] then return nil end
    return worst, tracked, mine, covered, asked, total
end

-- How far the zone `zone`'s map lies from the spot `at` (0 inside it), in yards; huge on another continent.
local function zoneGap(zone, at)
    local lo, hi, p = P.World(spot(zone, 0, 0)), P.World(spot(zone, 100, 100)), P.World(at)
    if not (lo and hi and p and lo[1] == p[1] and hi[1] == p[1]) then return huge end
    local function gap(v, a, b)
        local l, h = min(a, b), max(a, b)
        return v < l and l - v or v > h and v - h or 0
    end
    local d2, d3 = gap(p[2], lo[2], hi[2]), gap(p[3], lo[3], hi[3])
    return (d2 * d2 + d3 * d3) ^ 0.5
end
-- The best route for a need, from the Hub `from`: {zone, route, name, kind, start, reach, seconds, items}, or nil.
-- `kind` (Herbalism, Mining) with rank and goal: a skill trip on that kind's routes; nil: a supplies trip on any route
-- giving a tracked supply still short. `wanted` (wantedList): the supplies that join. Only routes whose loop starts
-- within RIDE_YARDS of the Hub or of `around` (where the round ended) count, and the ride is from the nearer of the two
-- (farm-routes 20, owner's decision 1: never a route far from where the round ends, Duskwood from Arathi).
local routeMemo, routeMemoSize = {}, 0
function G.BestRoute(kind, rank, goal, from, s, wanted, around)
    local cards, lookup = cardsData(), ns.FarmRoutes
    if not (cards and lookup and lookup.Decode and P.World(from)) then return nil end
    wanted = wanted or NONE
    local refs = {from}
    if type(around) == 'table' and P.World(around) then refs[2] = around end
    local level = tonumber(s.level) or 1
    local sig = {}
    for _, w in ipairs(wanted) do sig[#sig + 1] = format('%d:%d:%s', w.item, w.missing, w.short and 1 or 0) end
    for _, k in ipairs({'Herbalism', 'Mining', 'Skinning', 'Fishing'}) do sig[#sig + 1] = tostring(rankOf(s, k) or 0) end
    for _, r in ipairs(refs) do sig[#sig + 1] = format('%d:%.1f:%.1f', r.mapID, r.x or 0, r.y or 0) end
    local key = format('%s:%d:%d:%d:%s:%s', tostring(kind), rank or 0, goal or 0, level, tostring(P.flightStamp),
        table.concat(sig, ','))
    local memo = routeMemo[key]
    if memo then return memo.value end
    local speed, faction = P.RunSpeed(s), s.faction
    local skills, want = kind and skillsOf(kind), kind and KINDS[kind]
    -- A supplies trip looks only where its tracked supplies are (FarmRouteCards' zones per item), at lines that list one.
    local zones, marks = nil, {}
    if not kind then
        zones = {}
        for _, w in ipairs(wanted) do
            if w.short then
                marks[#marks + 1] = ',' .. w.item .. ':'
                for z in tostring(cards.zones and cards.zones[w.item] or ''):gmatch('%d+') do zones[tonumber(z)] = true end
            end
        end
        if not marks[1] then return nil end
    end
    local found = {}
    for zone, text in pairs(cards.cards) do
        local close = false
        if not zones or zones[zone] then
            for _, r in ipairs(refs) do if zoneGap(zone, r) <= RIDE_YARDS then close = true break end end
        end
        if close then
            pause()
            for line in text:gmatch('[^\n]+') do
                local fits
                if want then
                    fits = line:find('^%d+;' .. want .. ';') ~= nil
                else
                    local yields = ',' .. (line:match(';([^;]*);[%d,]*;%d+;%d+$') or '') .. ','
                    for i = 1, #marks do if yields:find(marks[i], 1, true) then fits = true break end end
                end
                local route = fits and lookup.Decode(zone, line)
                if route then pause() end
                if route and route.min_level <= level then
                    local seconds, reach = 0, rank or 0
                    if kind then seconds, reach = simulate(route, skills, rank, goal) end
                    local got, tracked, mine, covered, items, amount = supplyTime(route, wanted, s)
                    if seconds and reach >= (rank or 0) and (kind and reach > rank or not kind and tracked and tracked > 0) then
                        local start, d, ref = entry(route, refs)
                        if start and d <= RIDE_YARDS then
                            local ride = P.TravelSeconds(ref, start, speed, faction) or d / max(speed or 7, 1)
                            local gather = max(seconds, got or 0)
                            local total = gather + 2 * ride
                            -- Named by place and mobs (farm-routes 19), not after the items the route was built for.
                            found[#found + 1] = {zone = zone, route = route.route_id, name = route.trip_name or route.name,
                                kind = route.kind, start = start,
                                reach = reach, tracked = tracked or 0, mine = mine or 0, covered = covered or 0,
                                items = items or {}, rate = not kind and (amount or 0) * 3600 / max(total, 1) or nil,
                                gather = gather, seconds = total}
                        end
                    end
                end
            end
        end
    end
    sort(found, better)
    local best = found[1]
    -- A few answers kept (a skill search and a supplies search can alternate at one Hub).
    routeMemoSize = routeMemoSize + 1
    if routeMemoSize > 8 then routeMemo, routeMemoSize = {}, 1 end
    routeMemo[key] = {value = best}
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
        local at = R.HubSpot(h, map)
        local d = yards(at, start) or huge
        if not bestD or d < bestD then best, bestD = at, d end
    end
    return best
end
-- The step list's buttons on the trip's rows: Done (Main.lua's P.Done, saved as manual[id]) finishes that row; Skip
-- (P.Skip, a short deferral) skips the whole trip. Both marks are read once and taken off again, so a later trip's
-- rows start clean. Returns the steps marked done, and whether any was skipped.
-- The step list shows the trip as one card (GroupedSteps.lua's quest-route:gathering:<key>), and Skip there defers the
-- card's own id: in E.db.deferred, or in Completionist E.CompletionistQuestDeferred (the card is a quest step). That is
-- a skip of the trip too (live-audit 24: the owner's Skip did nothing). Done on the card (P.Done saves the card's id in
-- E.db.manual, live-audit 26) ends the trip the same way: done.card.
local CARD_ID = 'quest-route:gathering:'
local function marks()
    local db, now = E.db, E.Time and E.Time() or 0
    local done, skip = {}, false
    if type(db.manual) == 'table' then
        local ids = {}
        for id in pairs(db.manual) do if type(id) == 'string' and id:sub(1, #CARD_ID) == CARD_ID then ids[#ids + 1] = id end end
        for _, id in ipairs(ids) do done.card, db.manual[id] = true, nil end
    end
    for _, step in ipairs(STEPS) do
        local id = ID .. step
        if type(db.manual) == 'table' and db.manual[id] then done[step], db.manual[id] = true, nil end
        if type(db.deferred) == 'table' and db.deferred[id] then
            if db.deferred[id] > now then skip = true end
            db.deferred[id] = nil
        end
    end
    for _, list in ipairs({db.deferred, E.CompletionistQuestDeferred}) do
        if type(list) == 'table' then
            local ids = {}
            for id in pairs(list) do if type(id) == 'string' and id:sub(1, #CARD_ID) == CARD_ID then ids[#ids + 1] = id end end
            for _, id in ipairs(ids) do
                if type(list[id]) == 'number' and list[id] > now then skip = true end
                list[id] = nil
            end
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
-- The ring under way before this pass: the first ring block of the plan made last (QuestPlan's P.last); nil before any.
local function ringUnderWay()
    for _, b in ipairs(P.last and P.last.blocks or NONE) do if type(b) == 'table' and b.ringHub then return b end end
end
-- Where the round under way ends: the loop's last place (live-audit 38); else the last Stop of its Petal, walked the
-- way the ring goes (the ring's own data).
local function roundEnd(b)
    local loop = b and b.ringLoop
    local last = loop and loop.places and loop.places[#loop.places]
    if last then return spot(last.m or b.mapID, last.x, last.y) end
    local hub = b and b.ringData and b.ringHubIndex and b.ringData.hubs and b.ringData.hubs[b.ringHubIndex]
    local petal = hub and b.ringPetal and hub.petals and hub.petals[b.ringPetal]
    local stops = petal and petal.stops
    if not (stops and stops[1]) then return nil end
    local st = (b.ringWalk and b.ringWalk.dir == -1) and stops[1] or stops[#stops]
    return spot(b.mapID, st.x, st.y)
end
-- A trip starts only at a Hub of the ring under way, as a round wraps up there (farm-routes 20, owner's decision 1):
-- never at another ring's Hub the player passes on the way (Tarren Mill's flight path, the plan on Arathi). With no
-- ring under way yet (after a reload), only at a Hub of the ring of the zone the player stands in (live-audit 12).
-- Nor while a Petal is under way (live-audit 24; the Petal lock, zone-rings 26): a Hub passed mid-Petal, its own or
-- another the player rides through, starts nothing. Under way = a Petal lock not done, or any quest of the ring's
-- Petal the plan leads with still in the log (taken but not begun, so not locked yet; or the lock not yet re-marked
-- this pass). Once those quests are handed in, the round has wrapped up.
local function petalUnderWay(s, b)
    local lock = R.CurrentLock and R.CurrentLock()
    if lock and not lock.done then return true end
    for q in pairs(b and b.quests or NONE) do
        local l = s.quests and s.quests[q]
        if type(l) == 'table' and (l.inLog == true or l.inLog == 1) then return true end
    end
    return false
end
local function canStart(s)
    if R.holiday or R.HubAt(s.position) == nil then return false end
    local here = s.position.mapID
    local b = ringUnderWay()
    if petalUnderWay(s, b) then return false end
    -- A Capital Hub is a Hub of its Host Zone's ring (zone-rings 27).
    if b then return R.HostMap(here) == b.mapID end
    return R.Has(R.HostMap(here))
end

-- The trip's supplies now: each {item, target}, with the tracked part following the recipes still tracked (untracking
-- takes a recipe's items off; nothing is ever added to a trip under way).
-- A behind-pace part comes off once none of the professions that wanted it is behind any more, and a riding-along part
-- once nothing else is asked for (live-audit 27: the reason gone, its items go). A trip saved before carries neither
-- mark and keeps its parts.
local function stillBehind(profs, s)
    s = type(s) == 'table' and s or E.state
    local now = type(s) == 'table' and P.BehindProfessions and P.BehindProfessions(s.skills, tonumber(s.level) or 1) or NONE
    for _, r in ipairs(profs) do if now[r.profession] then return true end end
    return false
end
local function supplyTargets(trip, s)
    local list = {}
    if not trip.supplies then return list end
    local now = G.Tracked(snapshot(), trip.recipes or NONE)
    local rides, other = {}, trip.kind ~= nil
    for _, sp in ipairs(trip.supplies) do
        local path = sp.path or 0
        if sp.behind and not stillBehind(sp.behind, s) then path = 0 end
        local tracked = min(sp.tracked or 0, now[sp.item] or 0)
        local target = path + tracked
        if target > 0 then
            list[#list + 1] = {item = sp.item, target = target}
            if sp.ride and tracked == 0 then rides[#rides + 1] = #list else other = true end
        end
    end
    if not other then
        for k = #rides, 1, -1 do table.remove(list, rides[k]) end
    end
    return list
end
-- Every supply in the bags?
local function suppliesIn(list)
    for _, sp in ipairs(list) do if count(sp.item) < sp.target then return false end end
    return true
end
local function newTracked(skip, recipes)
    for id in pairs(recipes) do if not (skip.recipes and skip.recipes[id]) then return true end end
    return false
end

-- A trip saved before farm-routes 19 carries the route's own name ("Tarren Mill Lion Meat · …"): its card's trip name.
-- The trip's route, decoded from its card; nil when the card is gone.
local function tripRoute(trip)
    local cards, lookup = cardsData(), ns.FarmRoutes
    local text = cards and lookup and lookup.Decode and cards.cards[trip.zone]
    if not (text and type(trip.route) == 'number') then return nil end
    for line in text:gmatch('[^\n]+') do
        if line:find('^' .. trip.route .. ';') then return lookup.Decode(trip.zone, line) end
    end
end
-- A trip saved before farm-routes 19 carries the route's own name ("Tarren Mill Lion Meat · …"): its card's trip name.
local function tripNameOf(trip)
    local route = tripRoute(trip)
    return route and route.trip_name
end
-- Seconds of farming still ahead on the trip's route for its supplies (laps, respawn and yields from its card).
function G.TripSeconds(trip)
    local route = type(trip) == 'table' and tripRoute(trip)
    if not route then return nil end
    local list, extra = supplyTargets(trip), 0
    for _, sp in ipairs(list) do extra = extra + ((route.yields[sp.item] or NONE)[3] or 0) end
    local cycle, worst = max(route.lap_seconds + extra, route.respawn_seconds), 0
    for _, sp in ipairs(list) do
        local y = route.yields[sp.item]
        if y and y[1] > 0 then worst = max(worst, max(0, sp.target - count(sp.item)) * cycle / y[1]) end
    end
    return worst
end

-- A saved trip whose route starts beyond RIDE_YARDS of its ring's zone, or on another continent (decision 1). A spot
-- that can't be placed on the world map counts as near: never drop a trip on a measure that failed.
local function beyondRide(trip)
    local start = type(trip.start) == 'table' and trip.start
    if not (start and trip.map and P.World(start) and P.World(spot(trip.map, 0, 0)) and P.World(spot(trip.map, 100, 100))) then
        return false
    end
    return zoneGap(trip.map, start) > RIDE_YARDS
end

-- QuestPlan's P.Apply, before planning: carries the trip on, ends it, or starts one at a Hub. G.trip = the trip now.
function G.Update(s)
    G.trip = nil
    local db = E.db
    if not (db and type(s) == 'table' and type(s.position) == 'table') then return end
    db.planGather = nil                                   -- the old "Gather on this trip" goal (removed with ticket 13)
    local trip = db.gatheringTrip
    -- A trip not taken is dropped once the player is on another ring (farm-routes 20, owner's decision 3): a fresh one
    -- is offered at the next break, from there. One under way (its route reached) carries on.
    local here = s.position.mapID
    -- The ring is the one carrying where the player stands: Alterac is on the Hillsbrad ring, a Capital on its Host
    -- Zone's (live-audit 10, zone-rings 27).
    local ring = R.HostMap(here)
    -- Nor is one whose route starts beyond RIDE_YARDS of its ring's zone, wherever the player stands, a capital or the
    -- continent map included (live-audit 12).
    if type(trip) == 'table' and not trip.arrived and (beyondRide(trip)
        or (ring ~= R.HostMap(trip.map) and here ~= trip.zone and R.Has(ring) and (yards(s.position, trip.start) or huge) > ARRIVE_YARDS)) then
        db.gatheringTrip, trip = nil, nil
        marks()
    end
    if type(trip) == 'table' then
        local rank = trip.kind and rankOf(s, trip.kind)
        local done, skip = marks()
        -- Done on the card ends the trip as if its rows were done, and like Skip it is not offered again on this ring
        -- (the bags are still short, so the next Hub would start it straight again).
        if skip or done.card then
            db.gatheringSkip = db.gatheringSkip or {}
            if trip.kind then db.gatheringSkip[trip.kind] = {map = trip.map, urgent = trip.urgent} end
            if trip.supplies then db.gatheringSkip.supplies = {map = trip.map, recipes = trip.recipes or {}} end
            finish()
            return
        end
        if not trip.named then trip.name, trip.named = tripNameOf(trip) or trip.name, true end
        if done.train then trip.trained = true end
        if done.go then trip.arrived = true end
        if done.gather then trip.gathered = true end
        local supplies = supplyTargets(trip, s)
        local reached = trip.gathered or (not trip.kind or rank and rank >= trip.goal) and suppliesIn(supplies)
        if trip.kind and not rank or done.back or reached and R.HubAt(s.position) then finish() return end
        if not trip.arrived and (yards(s.position, trip.start) or huge) <= ARRIVE_YARDS then trip.arrived = true end
        G.trip = trip
        return
    end
    if not canStart(s) then return end
    local need = G.Need(s, here)
    local skip = need and db.gatheringSkip and db.gatheringSkip[need.kind]
    if type(skip) == 'table' then
        if R.HostMap(skip.map) ~= ring then db.gatheringSkip[need.kind] = nil
        elseif not (need.urgent and not skip.urgent) then need = nil end
    end
    -- Crafting needs: the player's tracked recipes still short of a routed supply call a trip, and so does a crafting
    -- profession behind its pace (crafting plan ticket 07); otherwise the leveling path's next crafts only ride along.
    local snap = snapshot()
    local tracked, recipes = G.Tracked(snap)
    local short = false
    for id, n in pairs(tracked) do if count(id) < n then short = true end end
    pause()
    local behind, _, behindWhy = G.BehindNeeds(s)
    pause()
    for id, n in pairs(behind) do if count(id) < n then short = true end end
    local supplySkip = db.gatheringSkip and db.gatheringSkip.supplies
    if short and type(supplySkip) == 'table' then
        if R.HostMap(supplySkip.map) ~= ring then db.gatheringSkip.supplies = nil
        elseif not newTracked(supplySkip, recipes) then short = false end
    end
    if not need and not short then return end
    local path = G.PathNeeds(snap)
    pause()
    for id, n in pairs(behind) do path[id] = max(path[id] or 0, n) end
    local wanted = wantedList(short and tracked or {}, path, behind)
    -- Measured from the Hub's own spot (the ride from the Hub; and the choice holds while the player walks about in it).
    local hubName, from = R.HubAt(s.position), nil
    for _, h in ipairs(ringHubs(here)) do if h.name == hubName then from = spot(here, h.x, h.y, h.name) end end
    from = from or spot(here, s.position.x, s.position.y)
    local around = roundEnd(ringUnderWay())
    local route
    if need then
        route = G.BestRoute(need.kind, need.rank, need.goal, from, s, wanted, around)
        if route and min(route.reach, need.goal) - need.rank < MIN_GAP then route = nil end
        if not route then need = nil end
    end
    if not need and short then route = G.BestRoute(nil, nil, nil, from, s, wanted, around) end
    if not route then return end
    local back = backHub(here, route.start)
    if not back then return end
    marks()
    local supplies = {}
    for _, w in ipairs(route.items or NONE) do
        -- Why each is asked for (live-audit 27): the professions behind pace that want it (their part comes off once
        -- none is behind), or the path's next crafts only riding along (`ride`: kept only beside another reason).
        local why = (w.path or 0) > 0 and behindWhy[w.item] or nil
        local profs
        for _, r in ipairs(why or NONE) do
            profs = profs or {}
            profs[#profs + 1] = {profession = r.profession, rank = r.rank, pace = r.pace, recipe = r.recipe}
        end
        supplies[#supplies + 1] = {item = w.item, tracked = w.tracked, path = w.path, behind = profs,
            ride = (w.path or 0) > 0 and not profs or nil}
    end
    trip = {kind = need and need.kind, goal = need and min(route.reach, need.goal), map = here, urgent = need and need.urgent,
        zone = route.zone, route = route.route, routeKind = route.kind, name = route.name, named = true,
        start = route.start, back = back, forNextZone = need and not need.urgent or nil,
        supplies = supplies[1] and supplies or nil, recipes = supplies[1] and recipes or nil}
    db.gatheringTrip = trip
    G.trip = trip
end
R.GatheringNow = function(s)
    if s then G.Update(s) end
    return G.trip
end

-- "Herbalism 72/100 · Bruiseweed 4/20": the skill and each supply against its goal.
local function progressOf(trip, s)
    local parts = {}
    if trip.kind then
        local rank = rankOf(s, trip.kind) or 0
        parts[1] = format('%s %d/%d', trip.kind, min(rank, trip.goal), trip.goal)
    end
    local items = false
    for _, sp in ipairs(supplyTargets(trip, s)) do
        parts[#parts + 1] = format('%s %d/%d', G.ItemName(sp.item), min(count(sp.item), sp.target), sp.target)
        items = true
    end
    -- The counts are the bags and the bank, and the line says so (live-audit 27).
    return table.concat(parts, ' · ') .. (items and ' (bags and bank)' or '')
end
-- Why the trip is under way, one short part per reason (live-audit 27; owner, 2026-12-14: "could that be made more
-- clear?"): "Herbalism 72, needs 100 for the next zone's herbs", "For First Aid (190, pace 215): Heavy Silk Bandage
-- needs Silk Cloth", "For Mithril Coif (tracked): Mageweave Cloth". A reason gone (the profession back on pace, the
-- recipe untracked) leaves the line with its items. Nil when the trip carries no reason (one saved before).
local NOUN = {Herbalism = 'herbs', Mining = 'ore'}
function G.WhyLine(trip, s)
    s = type(s) == 'table' and s or E.state
    local parts = {}
    if trip.kind then
        local rank = rankOf(s, trip.kind) or 0
        parts[1] = format('%s %d, needs %d for %s %s', trip.kind, rank, trip.goal,
            trip.forNextZone and 'the next zone\'s' or 'this zone\'s', NOUN[trip.kind] or 'nodes')
    end
    local S = ns.CraftingSession
    local function recipeName(id) return id and S and S.RecipeName and S.RecipeName(id) or nil end
    local targets = {}
    for _, sp in ipairs(supplyTargets(trip, s)) do targets[sp.item] = true end
    -- Behind pace: one part per profession, its recipes in the trip's own order.
    local level = tonumber(s.level) or 1
    local byProf, order = {}, {}
    for _, sp in ipairs(trip.supplies or NONE) do
        if targets[sp.item] and sp.behind and stillBehind(sp.behind, s) then
            for _, r in ipairs(sp.behind) do
                local b = byProf[r.profession]
                if not b then b = {r = r, recipes = {}, items = {}}; byProf[r.profession], order[#order + 1] = b, r.profession end
                local key = tostring(r.recipe)
                if not b.items[key] then b.items[key], b.recipes[#b.recipes + 1] = {}, r.recipe or false end
                local list = b.items[key]
                list[#list + 1] = G.ItemName(sp.item)
            end
        end
    end
    for _, name in ipairs(order) do
        local b = byProf[name]
        local rank = rankOf(s, name) or b.r.rank
        local pace = P.ProfessionPace and P.ProfessionPace(name, level) or b.r.pace
        local wants = {}
        for _, id in ipairs(b.recipes) do
            local items, recipe = table.concat(b.items[tostring(id or nil)], ', '), id and recipeName(id)
            wants[#wants + 1] = recipe and format('%s needs %s', recipe, items) or items
        end
        parts[#parts + 1] = format('For %s (%d, pace %d): %s', name, rank, pace, table.concat(wants, ', '))
    end
    -- Tracked recipes still tracked: their reagents on the trip.
    local snap = snapshot()
    local _, still = G.Tracked(snap, trip.recipes or NONE)
    local ids = {}
    for id in pairs(still) do ids[#ids + 1] = id end
    sort(ids)
    for _, id in ipairs(ids) do
        local items, own = {}, nil
        for _, r in ipairs(snap and snap.recipes or NONE) do
            if r.id == id and type(r.name) == 'string' then own = r.name end
            if r.id == id and type(r.reagents) == 'table' then
                for _, sp in ipairs(trip.supplies or NONE) do
                    if targets[sp.item] and (sp.tracked or 0) > 0 and r.reagents[sp.item] then items[#items + 1] = G.ItemName(sp.item) end
                end
            end
        end
        if items[1] then
            local name = own or snap and snap.recipeNames and snap.recipeNames[id] or recipeName(id) or ('Recipe ' .. id)
            parts[#parts + 1] = format('For %s (tracked): %s', name, table.concat(items, ', '))
        end
    end
    return parts[1] and table.concat(parts, '; ') or nil
end
-- "until Herbalism 100 · Bruiseweed 20"
local function untilOf(trip, list)
    local parts = {}
    if trip.kind then parts[1] = format('%s %d', trip.kind, trip.goal) end
    for _, sp in ipairs(list) do parts[#parts + 1] = format('%s %d', G.ItemName(sp.item), sp.target) end
    return table.concat(parts, ' · ')
end

-- The trip's rows now, in order (row._gathering = the profession, or 'Supplies').
function G.Rows(s)
    local trip = G.trip
    if not trip then return {} end
    local rank, cap
    if trip.kind then
        rank, cap = rankOf(s, trip.kind)
        if not rank then return {} end
    end
    local list = supplyTargets(trip, s)
    local out = {}
    local function add(step, title, detail, body, dest)
        out[#out + 1] = {id = ID .. step, kind = 'information', category = 'Gathering', title = title, detail = detail,
            body = body, destination = P.Spot(dest, title), questStep = false, planGathering = true,
            _gathering = trip.kind or 'Supplies'}
    end
    local going = not trip.gathered and (trip.kind and rank < trip.goal or not suppliesIn(list))
    local gate = going and trip.kind and not trip.trained and nextGate(trip, rank, cap, tonumber(s.level) or 1)
    if gate then
        local t = G.Trainer(trip.kind, gate.cap, s.position, s)
        if t then
            local title = format('Train %s %s', RANK_NAME[gate.cap] or 'the next rank of', trip.kind)
            add('train', title, t.name, format('%s at %s, so %s can go past %d on the route.', title, t.name, trip.kind, cap), t)
        end
    end
    if going then
        local goal = untilOf(trip, list)
        if not trip.arrived then
            add('go', 'Go to ' .. trip.name, nil, format('Ride to %s for %s.', trip.name, goal), trip.start)
        end
        local verb = VERB[trip.routeKind or KINDS[trip.kind or ''] or ''] or (trip.kind and 'Gather' or 'Farm')
        add('gather', verb .. ' around ' .. trip.name, 'until ' .. goal,
            format('Follow the loop around %s until %s (now %s). The Farming tab shows the loop on the map.',
                trip.name, goal, progressOf(trip, s)), trip.start)
    end
    add('back', 'Back to ' .. trip.back.name, nil, format('Back to %s; the ring carries on from there.', trip.back.name), trip.back)
    return out
end

-- A behind-pace profession whose reagents no route serves for this character: one note row each (crafting plan ticket
-- 07). Ticket 12 shows it as a line on the profession's block in the Professions section, not in the step list.
local NOTE = ID .. 'noroute:'
local function noted(id)
    local db = E.db
    if type(db) == 'table' and type(db.manual) == 'table' and db.manual[id] then return true end
    local untilTime = E.StepDeferredUntil and E.StepDeferredUntil(id)
    return untilTime and E.Time and untilTime > E.Time() or false
end
function G.NoteRows(s)
    local rows = {}
    local _, notes = G.BehindNeeds(s)
    for _, n in ipairs(notes) do
        local id = NOTE .. n.profession
        if not noted(id) then
            local names, reasons = {}, {}
            for i, item in ipairs(n.items) do
                local name = G.ItemName(item)
                if i <= 3 then names[#names + 1] = name end
                local why = n.why[item]
                reasons[#reasons + 1] = why == 'route' and format('GF has no Farm route for %s', name)
                    or format('%s needs %s', name, why)
            end
            local list = table.concat(names, ', ') .. (#n.items > 3 and format(' and %d more', #n.items - 3) or '')
            rows[#rows + 1] = {id = id, kind = 'information', category = 'Crafting', questStep = false,
                planProfessionNote = n.profession,
                title = format('%s: no Farm route for %s', n.profession, list),
                detail = format('%d behind its pace', n.behind),
                body = format('%s is %d behind its pace, and no Gathering trip can bring what its next crafts use: %s. '
                    .. 'Catching up needs the Auction House or a friend.', n.profession, n.behind, table.concat(reasons, '; '))}
        end
    end
    return rows
end

-- QuestPlan's P.Apply, once the plan is in `out`: the trip's rows go after the ring's own (live-audit 27, owner's answer
-- (b) of 2026-12-16: the ring's quests come first, and a quest picked up mid-trip goes ahead too; the trip runs once no
-- quest of the ring is ready to do or hand in), or after the must-do steps when the ring has none listed.
function G.Insert(out, plan, s, at)
    -- The trip's rows from an earlier pass leave first: the list can come back through here, and the owner saw every
    -- row twice (2026-12-07).
    for i = #out, 1, -1 do
        local row = out[i]
        if type(row) == 'table' and type(row.id) == 'string' and row.id:sub(1, #ID) == ID then
            table.remove(out, i)
            if at and i < at then at = at - 1 end
        end
    end
    -- The "no route" note is a line on the profession's block in the Professions section now (crafting plan ticket 12).
    local rows = G.trip and G.Rows(s) or {}
    if not rows[1] then return end
    -- The trip's own ring (not the next ring of the Band once this one's rows are done: spec review of live-audit 27).
    local home = R.HostMap(G.trip.map)
    local ring
    for _, b in ipairs(plan and plan.blocks or NONE) do if b.ringHub and R.HostMap(b.mapID) == home then ring = b break end end
    local pos
    if ring then
        -- Every round of this ring in the plan, not only the one under way.
        local mine = {}
        for _, b in ipairs(plan.blocks) do
            if b.ringHub and R.HostMap(b.mapID) == home then
                for _, st in ipairs(b.route or NONE) do if st.row then mine[st.row] = true end end
            end
        end
        for i, row in ipairs(out) do if type(row) == 'table' and mine[row] then pos = i + 1 end end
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
    s = s or E.state
    -- The why line under the heading, then the counts (live-audit 27).
    local why, counts = G.WhyLine(trip, s), progressOf(trip, s)
    return {key = format('%s:%d:%d', trip.kind or 'supplies', trip.zone, trip.route), title = 'Gathering trip',
        heading = 'Gathering trip · ' .. trip.name, why = why,
        progress = why and (counts ~= '' and why .. '\n' .. counts or why) or counts}
end

-- The trip's own time left, in seconds (live-audit 27): its farming (a skill trip's to its goal, and its supplies'),
-- the ride out while not there yet, and the ride back to the Hub.
function G.TripTime(trip, s)
    s = type(s) == 'table' and s or E.state
    if type(trip) ~= 'table' or type(s) ~= 'table' then return nil end
    local farm = G.TripSeconds(trip) or 0
    if trip.kind then
        local route, rank = tripRoute(trip), rankOf(s, trip.kind)
        local secs = route and rank and rank < trip.goal and simulate(route, skillsOf(trip.kind), rank, trip.goal)
        if secs then farm = max(farm, secs) end
    end
    local speed, faction = P.RunSpeed and P.RunSpeed(s), s.faction
    local function ride(a, b)
        if not (type(a) == 'table' and type(b) == 'table') then return 0 end
        return P.TravelSeconds and P.TravelSeconds(a, b, speed, faction) or (yards(a, b) or 0) / max(speed or 7, 1)
    end
    local out = trip.arrived and 0 or ride(s.position, trip.start)
    return farm + out + ride(trip.start, trip.back)
end
-- The Now line while the trip leads the list (QuestPlan's P.TripGroups): "Now: Gathering trip · <route> · about N
-- min", the trip's own time, not the ring block's (live-audit 27).
local tripGroups = P.TripGroups
if tripGroups then
    function P.TripGroups(visible, view)
        local groups, trips = tripGroups(visible, view)
        local trip, first = G.trip, type(visible) == 'table' and visible[1]
        local id = type(first) == 'table' and type(first.id) == 'string' and first.id or ''
        if not (groups and trips and trip and (id:sub(1, #ID) == ID or id:sub(1, #CARD_ID) == CARD_ID)) then return groups, trips end
        local secs = G.TripTime(trip, E.state) or 0
        local now = format('Now: Gathering trip · %s · about %d min', trip.name, max(1, floor(secs / 60 + 0.5)))
        return groups, {gen = trips.gen, now, trips[2], trips[3]}
    end
end
