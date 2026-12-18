-- The area loop (live-audit 38, ADR 0009): which Groves of a ring to work next, and the walk over them.
-- A Grove is a work spot of the ring, joined to a busier one within 400 yd; the same list whatever is held. The plan is
-- made from the Grove's side (owner's hard rules, 2026-12-16):
--   1. One visit per Grove. All of a Grove's quests in reach are done on the same visit; a return only for a follow-up of
--      work done there, or for enemies not yet in reach (a harder tier).
--   2. Every quest for a Grove the player can take is in the log before going, from every Hub.
--   3. Every available quest is picked up; level sets the order, never what is left behind.
--   4. No needless backtracking.
-- In reach: the quest's enemies at that Grove at most REACH levels above the player, and its minimum level met. A Grove
-- is ready when its quests are in reach and every Grove it waits on is ready too. None ready: the one a single visit can
-- finish ("If one journey to the grove can get all of the work done that is possible to do in that grove, then press for
-- it"), then the lowest, then the nearest.
-- Pure planning: RingPlan.lua gives the ring by quest, the player's state and the distances (see A.Plan).
local _, ns = ...
local A = {}
ns.AreaLoop = A

local pairs, ipairs, next, sort, tonumber, type = pairs, ipairs, next, table.sort, tonumber, type
local format, huge, max, min = string.format, math.huge, math.max, math.min
local NONE = {}
local SAME_GROVE, SPLIT_YARDS, INSIDE_YARDS, HUB = 400, 200, 100, 60
local REACH = 2           -- in reach: enemies at most two levels above the player (owner, "for now")
local SPREAD = 3          -- a Grove's quests more than this many levels above its easiest wait for a later visit
local STAY_LEVELS = 8     -- work this far above the player still counts as left behind at a Grove
local GREY_LEVELS = 6     -- a quest this far below the player is not offered by the loop
local LOW_FIRST, LOW_STEP = 300, 0.5   -- yd a level: a lower Grove comes before a higher one, half a level apart or more
local ROUNDS, FIT_TRIES = 12, 12       -- fixed counts, never a time: the same state always gives the same loop
local STRAIGHT = 1e5      -- yd: the cost of a Grove on a straight trip
local A_SECOND = 7        -- yd a second, for the clock of a timed quest
local FIGHT_SECONDS = 180 -- a guess: fighting at a Grove, a quest
A.SAME_GROVE, A.REACH = SAME_GROVE, REACH
-- The walled-off fresh areas inside the starting zones, by the area the quest data gives their quests: Camp Narache
-- (Red Cloud Mesa), the Valley of Trials, Deathknell, Northshire Valley, Coldridge Valley and Shadowglen. Everything
-- taken, worked or handed in there is finished before the player leaves, and nothing sends them back (owner,
-- 2026-12-17: "any quest that is completed in those areas needs to be fully addressed before the player leaves. There
-- should never be a reason to return.").
A.WALLED = {[220] = true, [363] = true, [154] = true, [9] = true, [132] = true, [188] = true}
A.NEAR = 400   -- yd: every pickup this close to the start comes before the first Grove (build plan, "take everything near")

-- Timed quests (warcraft.wiki.gg, classicdb.ch; Forever unconfirmed): seconds from taking to handing in. The walk keeps
-- the time to the hand-in under `goal`; a timed quest is never taken in passing. `straight`: no Grove between taking it
-- and handing it in (owner, live-audit 38: Zamah only on a straight trip to Thunder Bluff).
A.TIMED = {[812] = {limit = 45 * 60, goal = 35 * 60}, [853] = {limit = 45 * 60, goal = 35 * 60, straight = true}, [1824] = {limit = 30 * 60, goal = 22 * 60}}

local function pause()
    local E = ns.Forever
    local f = E and E.PlanPause
    if f then f() end
end
local function key(p) return format('%d:%.2f,%.2f', p.mapID, p.x, p.y) end
local function size(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end

-- ------------------------------------------------ enemies
-- An NPC's level as an enemy of `faction`, negative for an elite; nil when it is friendly or not known.
function A.EnemyLevel(npc, faction)
    local data = ns.ForeverEnemyLevels
    local level = data and data.levels and data.levels[npc]
    if not level then return nil end
    local side = data.friendly and data.friendly[npc]
    if side and side == (faction == 'Alliance' and 'A' or 'H') then return nil end
    return level
end
-- Where an objective is done: the NPCs or objects it names.
local function targetsOf(o, sources)
    if o.kind == 'kill' then return {{kind = 'npc', id = o.target}} end
    if o.kind == 'object' then return {{kind = 'object', id = o.target}} end
    if o.kind == 'item' then return sources[o.target] or NONE end
    return NONE
end

-- ------------------------------------------------ the ring's Groves
-- c: {map, where = {[q] = {pickup, turnin, work}}, fact(q), dist(a, b), spawns, sources}. Fixed for a ring and side:
-- the caller keeps the result. Returns {list = {{at, qs}}, of = {[spot key] = index}, serves, inside, escort}.
function A.Groves(c)
    local where, fact, dist, spawns, sources = c.where, c.fact, c.dist, c.spawns or NONE, c.sources or NONE
    local escort = {}
    for q in pairs(where) do
        for _, o in ipairs((fact(q) or NONE).objectives or NONE) do if o.kind == 'event' then escort[q] = true end end
    end
    local spots, list = {}, {}
    for q, w in pairs(where) do
        if fact(q) then
            for _, g in ipairs(w.work) do
                local k = key(g)
                if not spots[k] then
                    spots[k] = {at = g, n = 0, k = k, qs = {}}
                    list[#list + 1] = spots[k]
                end
                spots[k].n, spots[k].qs[q] = spots[k].n + 1, true
            end
        end
    end
    -- Two spots more than 200 yd apart stay two Groves when a quest of one opens a quest of the other: joined, the
    -- follow-up would force a return to ground that isn't the same.
    local function opens(a, b)
        for q in pairs(b) do
            if not escort[q] then
                for _, pr in ipairs((fact(q) or NONE).prerequisites or NONE) do
                    if a[pr.pre] and not a[q] and not b[pr.pre] then return true end
                end
            end
        end
        return false
    end
    sort(list, function(a, b)
        if a.n ~= b.n then return a.n > b.n end
        return a.k < b.k
    end)
    local groves, of = {}, {}
    for _, v in ipairs(list) do
        local into
        for i, g in ipairs(groves) do
            local d = dist(g.at, v.at)
            if d <= SAME_GROVE and not (d > SPLIT_YARDS and (opens(v.qs, g.qs) or opens(g.qs, v.qs))) then into = i break end
        end
        if not into then
            groves[#groves + 1] = {at = v.at, k = v.k, qs = {}, spots = {}}
            into = #groves
        end
        for q in pairs(v.qs) do groves[into].qs[q] = true end
        table.insert(groves[into].spots, v.at)
        of[v.k] = into
    end
    pause()
    -- Which objectives each Grove of a quest serves. Two Groves that serve the same one are a choice: either is enough.
    local serves = {}
    for q, w in pairs(where) do
        local f = fact(q)
        if f and w.work[1] then
            pause()
            local O, all = f.objectives or NONE, {}
            serves[q] = all
            for _, s in ipairs(w.work) do
                local g = of[key(s)]
                all[g] = all[g] or {}
                if #O == 1 then all[g][1] = true
                else
                    for i, o in ipairs(O) do
                        for _, v in ipairs(targetsOf(o, sources)) do
                            for _, p in pairs(spawns[v.kind .. ':' .. v.id] or NONE) do
                                if type(p) == 'table' and p.mapID == s.mapID and dist(p, s) <= SAME_GROVE + HUB then all[g][i] = true break end
                            end
                        end
                    end
                    if not next(all[g]) then all[g]['place ' .. g] = true end   -- not known: it must be visited
                end
            end
        end
    end
    pause()
    -- A lone giver within 100 yd of one of a Grove's objectives stands inside that Grove.
    local points, inside = {}, {}
    for q, w in pairs(where) do
        if w.work[1] then pause() end
        -- Only quests with facts have Groves (above): a ring quest the data doesn't know has none.
        for _, s in ipairs(fact(q) and w.work or NONE) do
            local g = of[key(s)]
            points[g] = points[g] or {}
            for _, o in ipairs(not escort[q] and (fact(q) or NONE).objectives or NONE) do
                for _, v in ipairs(targetsOf(o, sources)) do
                    for _, p in pairs(spawns[v.kind .. ':' .. v.id] or NONE) do
                        if type(p) == 'table' and p.mapID == c.map and dist(p, groves[g].at) <= SAME_GROVE + HUB then table.insert(points[g], p) end
                    end
                end
            end
        end
    end
    pause()
    for _, w in pairs(where) do
        for _, p in ipairs(w.pickup) do
            local k = key(p)
            if not p.name and p.mapID == c.map and not inside[k] then
                if of[k] then inside[k] = of[k]
                else
                    local best, bd
                    for g, v in ipairs(groves) do
                        if dist(v.at, p) <= SAME_GROVE then
                            for _, x in ipairs(points[g] or NONE) do
                                local d = dist(x, p)
                                if d <= INSIDE_YARDS and (not bd or d < bd) then best, bd = g, d end
                            end
                        end
                    end
                    inside[k] = best
                end
            end
        end
    end
    return {list = groves, of = of, serves = serves, inside = inside, escort = escort}
end

-- ------------------------------------------------ which Groves now
-- c (as A.Groves, plus): level, faction, pos, held = {[q] = {ready, left = {spots}, did = {[objective] = true}}},
-- done = {[q] = true}, offered(q, done, anyLevel), insideOnly(q), needsGroup(q), visited = {[grove key] = true}; shown(q),
-- optional: whether the player's plan has its pickup now.
local function levelOf(c, q) local f = c.fact(q) return f and tonumber(f.level or f.min_level) or 0 end

-- How much harder a Grove's fight is than its enemies' top level (live-audit 49, the owner's P2 and P3): linked packs
-- count one level higher, except for pet classes, tanks and healers (c.sturdy); single normal enemies one level lower
-- for a hunter or warlock whose pet is within two levels (c.pet), so they reach +3.
local function harder(c, pack, elite)
    if pack and not c.sturdy then return 1 end
    if c.pet and not pack and not elite then return -1 end
    return 0
end

-- How far above the player a quest with work at a Grove may be: REACH, one more with a pet to tank (its enemies are
-- still checked one by one: packs and elites stay out).
local function upTo(c) return REACH + (c.pet and 1 or 0) end

local function enemyAt(c, G, memo, q, g)
    local k = q .. ':' .. g
    if memo[k] then return memo[k], memo[k .. 'e'] end
    local spawns, sources, spots = c.spawns or NONE, c.sources or NONE, G.list[g].spots or {G.list[g].at}
    -- An enemy at the Grove: one spawn within 400 yd of any of its work spots.
    local packs = (ns.ForeverEnemyLevels or NONE).pack or NONE
    -- An enemy's level here, and how much harder it fights (packs, pets); nil when none stands near the Grove.
    local function level(npc)
        local l = A.EnemyLevel(npc, c.faction)
        if not l then return nil end
        for _, p in pairs(spawns['npc:' .. npc] or NONE) do
            if type(p) == 'table' then
                for _, at in ipairs(spots) do
                    if p.mapID == at.mapID and c.dist(p, at) <= SAME_GROVE then
                        if l < 0 then return max(-l, levelOf(c, q)), -l end
                        return l, nil, packs[npc] == true
                    end
                end
            end
        end
    end
    -- Per objective its easiest source (lowest level once packs and pets count); the Grove is as hard as the hardest.
    local high, top, elite
    for _, o in ipairs((c.fact(q) or NONE).objectives or NONE) do
        local best, bestTop, bestElite
        local function take(npc)
            local l, el, pack = level(npc)
            local h = l and l + harder(c, pack, el)
            if h and (not best or h < best) then best, bestTop, bestElite = h, l, el end
        end
        if o.kind == 'kill' then take(o.target)
        elseif o.kind == 'item' then
            for _, v in ipairs(sources[o.target] or NONE) do if v.kind == 'npc' then take(v.id) end end
        end
        if best then high, top = max(high or best, best), max(top or bestTop, bestTop) end
        -- An elite the quest needs here, at or above the player's level: group work, never solo (the owner's P3).
        if bestElite and bestElite >= c.level then elite = true end
    end
    if top and top > levelOf(c, q) + 6 then high, elite = nil, nil end   -- a level that can't be right (Echeyakee: 60)
    memo[k], memo[k .. 'e'] = high or levelOf(c, q), elite or false
    return memo[k], memo[k .. 'e']
end

-- In the area: on the ring's own map or a Capital Hub's (c.maps; only c.map when none is given).
local function inArea(c, p) if c.maps then return c.maps[p.mapID] == true end return p.mapID == c.map end

-- What a quest still needs before it can be taken: nil = never here; else {min = level, chain = {quests first}}.
local function unlocker(c)
    local memo = {}
    local function onMap(list) for _, p in ipairs(list) do if not inArea(c, p) then return false end end return true end
    local function unlock(q, seen)
        if c.held[q] then return {min = 0, chain = {}} end
        if c.offered(q, c.done, true) then return {min = (c.fact(q) or NONE).min_level or 1, chain = {}} end
        if seen[q] then return nil end
        seen[q] = true
        local f = c.fact(q) or NONE
        local out, any, anyOk, done = {min = f.min_level or 1, chain = {}}, false, false, {}
        for k in pairs(c.done) do done[k] = true end
        local function usable(p)
            if c.done[p] then return {min = 0, chain = {}} end
            local w = c.where[p]
            if not w or not c.fact(p) or c.insideOnly(p) or not w.turnin[1] then return nil end
            if not c.held[p] and not w.pickup[1] then return nil end
            if not onMap(w.work) then return nil end
            return unlock(p, seen)
        end
        local function use(p, u)
            done[p] = true
            if not c.done[p] then out.chain[p] = true end
            for k in pairs(u.chain) do out.chain[k], done[k] = true, true end
            out.min = max(out.min, u.min)
        end
        for _, p in ipairs(f.prerequisites or NONE) do
            if not p.breadcrumb then
                local pre = tonumber(p.pre) or 0
                -- Held first (a helper: Finding the Antidote is taken while Need for a Cure is in the log, live-audit
                -- 53): taken once that quest is picked up on the loop; never when it can't be.
                if pre < 0 then
                    local h = -pre
                    if not c.held[h] then
                        local w = c.where[h]
                        if c.done[h] or not w or not c.fact(h) or c.insideOnly(h) or not w.pickup[1] or not w.turnin[1] or not onMap(w.work) then return nil end
                        local u = unlock(h, seen)
                        if not u then return nil end
                        out.holds = out.holds or {}
                        out.holds[#out.holds + 1] = h
                        for k in pairs(u.chain) do out.chain[k], done[k] = true, true end
                        out.min = max(out.min, u.min)
                    end
                elseif p.mode == 'all' then
                    local u = usable(pre)
                    if not u then return nil end
                    use(pre, u)
                else
                    any = true
                    if not anyOk then
                        local u = usable(pre)
                        if u then anyOk = true use(pre, u) end
                    end
                end
            end
        end
        if any and not anyOk then return nil end
        if not next(out.chain) and not out.holds or not c.offered(q, done, true, out.holds) then return nil end
        return out
    end
    return function(q)
        if memo[q] == nil then memo[q] = unlock(q, {}) or false end
        return memo[q] or nil
    end
end

-- The ring's quests now, each with its Groves, what it waits for and how high it is at each.
local function pool(c, G)
    local P, unlock, memo = {}, unlocker(c), {}
    local function onMap(list) for _, p in ipairs(list) do if not inArea(c, p) then return false end end return true end
    local n = 0
    for q, w in pairs(c.where) do
        local held = c.held[q]
        -- A held quest worked here but handed in elsewhere (Components of Importance: Bodley) is the loop's too: its
        -- work is done on the visit, its hand-in is no place of the loop.
        if c.fact(q) and onMap(w.work) and not c.done[q] and not c.insideOnly(q) and (w.turnin[1] or held and w.work[1])
            and (held or (c.full or levelOf(c, q) >= c.level - GREY_LEVELS) and w.pickup[1]) then
            local u = unlock(q)
            if u then
                local e = {q = q, level = levelOf(c, q), min = u.min, chain = u.chain, held = held ~= nil, ready = held and held.ready or false, groves = {}}
                e.offered = not e.held and not next(u.chain) and not u.holds and u.min <= c.level
                -- holds: quests to pick up first (this one helps them); helps: the quests it helps, handed in after it.
                e.holds = u.holds
                for _, p in ipairs((c.fact(q) or NONE).prerequisites or NONE) do
                    if (tonumber(p.pre) or 0) < 0 then e.helps = e.helps or {} e.helps[#e.helps + 1] = -p.pre end
                end
                -- On offer, but the plan has no pickup for it among the ring's own steps (one planned only where a loop
                -- stops anyway): it never makes a Grove worth going to by itself.
                e.hidden = e.offered and c.shown ~= nil and not c.shown(q)
                for _, g in ipairs(held and held.left or w.work) do
                    local i = G.of[key(g)]
                    if i then e.groves[i] = g end
                end
                P[q] = e
            end
            -- A quest's chain may take several ms to read (Eligible on each step): a pause after each one.
            n = n + 1
            pause()
        end
    end
    -- A choice of Groves: drop the ones not needed. First one already visited, then one that would make a circle of
    -- waits, then one where another Grove of the quest is seen first anyway, then one a follow-up is worked at, then
    -- the one with fewer other quests.
    local busy = {}
    for _, e in pairs(P) do for g in pairs(e.groves) do busy[g] = (busy[g] or 0) + 1 end end
    for q, e in pairs(P) do
        local serves = G.serves[q]
        if serves and size(e.groves) > 1 then
            local done = c.held[q] and c.held[q].did or NONE
            while true do
                local drop, dk
                for g in pairs(e.groves) do
                    local extra = true
                    for i in pairs(serves[g] or NONE) do
                        if not done[i] then
                            local other = false
                            for h in pairs(e.groves) do if h ~= g and (serves[h] or NONE)[i] then other = true end end
                            if not other then extra = false end
                        end
                    end
                    if extra then
                        local follow, circle, second = 0, 0, 0
                        for _, o in pairs(P) do
                            if o.chain[q] and o.groves[g] then follow = 1 end
                            if o.q ~= q and o.groves[g] then
                                for ch in pairs(o.chain) do
                                    local pc = ch ~= q and P[ch]
                                    for h in pairs(pc and pc.groves or NONE) do
                                        if h ~= g then
                                            if e.groves[h] then second = 1 end
                                            for _, o2 in pairs(P) do if o2.chain[q] and o2.groves[h] then circle = 1 end end
                                        end
                                    end
                                end
                            end
                        end
                        local k = ((c.visited or NONE)[G.list[g].k] and 1e6 or 0) + circle * 1e5 + second * 5e4 + follow * 1e3 - (busy[g] or 0) + g / 1e3
                        if not dk or k > dk then drop, dk = g, k end
                    end
                end
                if not drop then break end
                e.groves[drop] = nil
            end
        end
    end
    pause()
    for _, e in pairs(P) do
        e.need, e.at = e.min, {}
        -- A Grove where the quest needs an elite at or above the player's level is no solo work: left out while the
        -- quest has another Grove, else the quest is group work (live-audit 49).
        local solo, elite = false, {}
        for g in pairs(e.groves) do
            local _, el = enemyAt(c, G, memo, e.q, g)
            if el then elite[#elite + 1] = g else solo = true end
        end
        if solo then for _, g in ipairs(elite) do e.groves[g] = nil end end
        for g in pairs(e.groves) do
            e.at[g] = max(e.min, enemyAt(c, G, memo, e.q, g) - REACH)
            e.need = max(e.need, e.at[g])
        end
        if not next(e.groves) then e.need = max(e.min, e.level - REACH) end
        e.group = c.needsGroup(e.q) or (elite[1] ~= nil and not solo)
    end
    for _, e in pairs(P) do
        e.chainNeed, e.before = e.min, {}
        for ch in pairs(e.chain) do
            local o = P[ch]
            if o then
                for g in pairs(o.groves) do e.before[g] = true end
                e.chainNeed = max(e.chainNeed, o.need)
            else e.lost = true end
        end
        e.key = {}
        for g in pairs(e.groves) do
            e.at[g] = max(e.at[g], e.chainNeed)
            e.key[g] = e.at[g] + REACH
        end
        e.need = max(e.need, e.chainNeed)
    end
    -- A quest that uses an item another quest's work gives (requiredSourceItems): the loop works that quest's Grove
    -- first (A.Order).
    local gives, ids = {}, {}
    for q in pairs(P) do ids[#ids + 1] = q end
    sort(ids)
    for _, q in ipairs(ids) do
        for _, o in ipairs((c.fact(q) or NONE).objectives or NONE) do
            if o.kind == 'item' and o.target then
                gives[o.target] = gives[o.target] or {}
                table.insert(gives[o.target], q)
            end
        end
    end
    for _, q in ipairs(ids) do
        for _, item in ipairs((c.fact(q) or NONE).requiredSourceItems or NONE) do
            for _, src in ipairs(gives[item] or NONE) do
                if src ~= q then
                    P[q].needs = P[q].needs or {}
                    table.insert(P[q].needs, src)
                end
            end
        end
    end
    return P
end

-- Each Grove's visit: every quest worked there that belongs to it now (`tier`), and what waits for later.
local function visits(c, G, P, wait)
    local V = {}
    for _, e in pairs(P) do
        if not e.ready and not e.lost then
            for g in pairs(e.groves) do
                V[g] = V[g] or {all = {}}
                table.insert(V[g].all, e)
            end
        end
    end
    for g, v in pairs(V) do
        v.tier, v.later = {}, {}
        local lo
        for _, e in ipairs(v.all) do
            if not e.before[g] and (wait or e.min <= c.level) and not e.group and (not lo or e.key[g] < lo) then lo = e.key[g] end
        end
        -- Only group quests left here: they lead the visit themselves, to do or to skip.
        if not lo then
            for _, e in ipairs(v.all) do
                if not e.before[g] and (wait or e.min <= c.level) and (not lo or e.key[g] < lo) then lo = e.key[g] end
            end
        end
        for _, e in ipairs(v.all) do
            if e.before[g] or not lo or not wait and e.min > c.level or e.key[g] > max(lo + SPREAD, c.level + REACH) then
                table.insert(v.later, e)
            else table.insert(v.tier, e) end
        end
        -- The Grove the player stands in: everything there in reach now is this visit's, so a level gained mid-Grove
        -- never sends the player away from work they can do (one visit per Grove; the harder tier is a return's reason).
        if c.pos and c.dist(c.pos, G.list[g].at) <= SAME_GROVE then
            local now, rest = {}, {}
            for _, e in ipairs(v.all) do
                -- In reach: its enemies at most two levels above (packs and pets counted), the quest itself at most
                -- upTo(c) above.
                if not e.before[g] and e.at[g] <= c.level and e.level <= c.level + upTo(c) then now[#now + 1] = e else rest[#rest + 1] = e end
            end
            if now[1] then v.tier, v.later = now, rest end
        end
        v.need, v.before = 0, {}
        for _, e in ipairs(v.tier) do
            v.need = max(v.need, e.at[g])
            for b in pairs(e.before) do if b ~= g then v.before[b] = true end end
        end
        if not v.tier[1] then V[g] = nil end
    end
    -- Two Groves that wait for each other: the one the player must come back to anyway (or has fewer such quests) first.
    local ids = {}
    for g in pairs(V) do ids[#ids + 1] = g end
    sort(ids)
    local function weight(g, h)
        local back, n = 0, 0
        for _, e in ipairs(V[g].all) do if e.before[g] then back = 1 end end
        for _, e in ipairs(V[g].tier) do if e.before[h] then n = n + 1 end end
        return back, n
    end
    for _, g in ipairs(ids) do
        for _, h in ipairs(ids) do
            if g < h and V[g] and V[h] and V[g].before[h] and V[h].before[g] then
                local bg, ng = weight(g, h)
                local bh, nh = weight(h, g)
                local first, other = g, h
                if bh > bg or bh == bg and nh < ng then first, other = h, g end
                local v, keep = V[first], {}
                v.need, v.before = 0, {}
                for _, e in ipairs(v.tier) do
                    if e.before[other] then table.insert(v.later, e)
                    else
                        keep[#keep + 1] = e
                        v.need = max(v.need, e.at[first])
                        for b in pairs(e.before) do if b ~= first then v.before[b] = true end end
                    end
                end
                v.tier = keep
                if not keep[1] then V[first] = nil end
            end
        end
    end
    return V
end

-- The Groves to go to now: those ready, with whatever they wait on ready too. None ready: the one a single visit can
-- finish, then the lowest, then the nearest; returned with its level as `short`.
local function choose(c, G, V, skip)
    local state, put = {}, {}
    -- A quest before one of its own is left for a later visit elsewhere: this Grove waits for that visit.
    for g, v in pairs(V) do
        for _, e in ipairs(v.later) do
            put[e.q] = put[e.q] or {}
            put[e.q][g] = true
        end
    end
    local function held(g)
        for _, e in ipairs(V[g].tier) do
            for ch in pairs(e.chain) do for g2 in pairs(put[ch] or NONE) do if g2 ~= g then return true end end end
        end
        return false
    end
    -- A Grove whose work now is only pickups the plan doesn't show is not worth going to.
    local function worth(g)
        for _, e in ipairs(V[g].tier) do if not e.hidden then return true end end
        return false
    end
    local function ok(g)
        if not V[g] then return true end
        if state[g] ~= nil then return state[g] ~= false end
        state[g] = 1
        local r = V[g].need <= c.level and not held(g) and not skip[g] and worth(g)
        for b in pairs(V[g].before) do if r and not ok(b) then r = false end end
        state[g] = r
        return r
    end
    local set, n = {}, 0
    for g in pairs(V) do if ok(g) then set[g], n = true, n + 1 end end
    if n > 0 then return set end
    local best, bk
    for g, v in pairs(V) do if (not skip[g] or not next(skip)) and worth(g) then
        local need, open, stack = 0, {}, {g}
        while #stack > 0 do
            local x = table.remove(stack)
            if V[x] and not open[x] then
                open[x], need = true, max(need, V[x].need)
                for b in pairs(V[x].before) do stack[#stack + 1] = b end
            end
        end
        local d = c.dist(c.pos, G.list[g].at)
        -- "If one journey to the grove can get all of the work done that is possible to do in that grove, then press for
        -- it" (owner, 2026-12-16): a Grove that would leave work behind, other than follow-ups of its own, comes last.
        local stay = 0
        for _, e in ipairs(v.later) do if not e.before[g] and e.key[g] <= c.level + STAY_LEVELS then stay = 1 end end
        if need > c.level + REACH then stay = 2 end
        if not bk or stay < bk[3] or stay == bk[3] and (need < bk[1] or need == bk[1] and d < bk[2]) then best, bk = open, {need, d, stay} end
    end end
    return best, bk and bk[1]
end

-- A walled-off starting area (A.WALLED) is finished before the player leaves it, in two parts. While its own work is
-- left (quests handed in there), the loop is that work only: nothing outside, and not the quests given there that are
-- handed in outside. Then one loop takes those (Rites of the Earthmother and A Task Unfinished to Bloodhoof, The
-- Adventurer) and walks out with them, so none is fetched from outside later. Live-audit 47: a fresh Tauren took the
-- Bloodhoof deliveries at level 4 with The Battleboars still to do, and later walked back up the mesa for The
-- Battleboars and A Task Unfinished. Only while the player is still inside (near its quests' places): a quest of it
-- skipped there never pulls him back from Bloodhoof.
local function walledOnly(c, P)
    local inside, spots = {}, {}
    for q in pairs(P) do
        local f = c.fact(q)
        if f and A.WALLED[f.zone_area] then
            inside[q] = true
            for _, p in ipairs(c.where[q].pickup) do spots[#spots + 1] = p end
        end
    end
    -- Any spot of `list` within `yards` of one of `of`.
    local function meets(list, of, yards)
        for _, a in ipairs(list) do
            for _, p in ipairs(of) do if a.mapID == p.mapID and c.dist(a, p) <= yards then return true end end
        end
        return false
    end
    local function near(list) return meets(list, spots, HUB) end
    -- Also given there, whatever area the data files it under (Forever's The Adventurer at Camp Narache).
    for q in pairs(P) do if not inside[q] and near(c.where[q].pickup) then inside[q] = true end end
    -- Handed in outside: where quests of the outside are given (Bloodhoof, Goldshire, Brill). Not Grace of An'she's
    -- hand-in on the far side of the mesa, where nobody gives a quest.
    local towns = {}
    for _, w in pairs(c.where) do
        for _, p in ipairs(w.pickup) do if not near({p}) then towns[#towns + 1] = p end end
    end
    local function outside(list) return meets(list, towns, HUB) end
    -- Left to do: taken already, or on offer in reach now (shown by the plan: not the Valley of Trials' Burning Blade
    -- pair or a class letter, which it never offers).
    local function left(e) return e.held or e.offered and not e.hidden and e.level <= c.level + upTo(c) end
    local own, out = {}, false
    for q in pairs(inside) do
        if not outside(c.where[q].turnin) then own[q] = true
        elseif left(P[q]) and not P[q].held then out = true end
    end
    local work = false
    for q in pairs(own) do work = work or left(P[q]) end
    if not (work or out) then return false end
    -- The player is inside: within a Grove's reach of where its own quests are given or handed in. Not of their
    -- Groves: a ring's Grove may reach past the wall (Elwynn's 52.5,59.1, 354 yd from Goldshire, holds Northshire work).
    local places = {}
    for q in pairs(own) do
        for _, k in ipairs({'pickup', 'turnin'}) do for _, p in ipairs(c.where[q][k]) do places[#places + 1] = p end end
    end
    if not (c.pos and meets({c.pos}, places, SAME_GROVE)) then return false end
    for q, e in pairs(P) do
        if not (work and own[q] or not work and inside[q]) then P[q] = nil
        elseif work then
            -- Nor a follow-up that leads out, carried with the quest before it (Rite of Strength, then Rites of the
            -- Earthmother): it waits for the way out.
            local keep = {}
            for ch, v in pairs(e.chain) do if own[ch] then keep[ch] = v end end
            e.chain = keep
        end
    end
    return true
end
-- Is spot p in Grove g's reach?
local function inGrove(c, G, g, p)
    local at = G.list[g].at
    return p.mapID == at.mapID and c.dist(p, at) <= SAME_GROVE
end
-- Is one of the quests in chain handed in within Grove g's reach?
local function handedInBy(c, G, g, chain)
    for ch in pairs(chain) do
        for _, p in ipairs(c.where[ch].turnin) do
            if inGrove(c, G, g, p) then return true end
        end
    end
    return false
end
-- The Groves a level-up's new loop keeps even if the old loop passed them: those with work a return would be allowed
-- for (hard rule 1), so leaving them for the next loop would pull the player back from farther off (live-audit 47,
-- Zephras Isle: the Alliance walk went on to Shen'dar and came back to Thendal at level 6). Two kinds of work count:
--   - a quest held, not ready, that was in reach at the old loop's level (c.passedLevel): Reading the Ley Lines, whose
--     leyline the old loop passed without visiting;
--   - a follow-up not held yet, in reach now, whose quests before it are all held or on offer and one of them is handed
--     in within that Grove's reach: Aggressive Encroachment and Foul Matriarch, opened by Aetheen of the Gales at
--     Rorian's camp.
-- What the new level alone brings in reach there stays the next loop's (area-loop part 6).
local function returnable(c, G, P)
    local keep = {}
    for _, e in pairs(P) do
        if e.held and not e.ready and e.need <= (c.passedLevel or -1) then
            for g in pairs(e.groves) do keep[g] = true end
        elseif not e.held and next(e.chain) and e.level <= c.level + upTo(c) then
            local open = true
            for ch in pairs(e.chain) do open = open and P[ch] ~= nil and (P[ch].held or P[ch].offered) end
            for g in pairs(open and e.groves or NONE) do
                if handedInBy(c, G, g, e.chain) then keep[g] = true end
            end
        end
    end
    return keep
end
-- The loop's quests now, as A.Order takes them, and the Groves chosen. nil when the ring has nothing to work.
-- `passed`: Groves the loop has left, not gone back to now; inside a walled-off starting area they are (nothing there
-- is left behind).
function A.Plan(c, G, skip, passed)
    skip = skip or NONE
    local P = pool(c, G)
    local walled = walledOnly(c, P)
    if not walled and passed and next(passed) then
        local both = {}
        for g in pairs(skip) do both[g] = true end
        -- A passed Grove stays out unless it has returnable work and the player is still within its reach.
        local keep = returnable(c, G, P)
        for g in pairs(passed) do
            if not (keep[g] and c.pos and c.dist(c.pos, G.list[g].at) <= SAME_GROVE) then both[g] = true end
        end
        skip = both
    end
    pause()
    local V = visits(c, G, P, true)
    local set, short = choose(c, G, V, skip)
    if short then
        -- Nothing can wait any longer: what can be taken now.
        V = visits(c, G, P, false)
        set, short = choose(c, G, V, skip)
    end
    -- Whether the Groves chosen have any work in reach now (shown, its enemies at most two levels above).
    local function reachable(chosen)
        for g in pairs(chosen or NONE) do
            for _, e in ipairs(V[g] and V[g].tier or NONE) do if not e.hidden and e.key[g] <= c.level + REACH then return true end end
        end
        return false
    end
    if short and (short > c.level + REACH or not reachable(set)) then
        -- Too far off as a whole, or nothing of it in reach yet: only what is in reach, at the nearest Grove that has
        -- any; else nothing for now.
        local best, bd
        for g, v in pairs(V) do
            local t = {}
            -- In reach: its enemies at most two levels above (owner, 2026-12-16); `at` is already two below them.
            local any = false
            for _, e in ipairs(v.tier) do
                if e.at[g] <= c.level and not next(e.chain) then t[#t + 1], any = e, any or not e.hidden end
            end
            if any then
                local d = c.dist(c.pos, G.list[g].at)
                if not bd or d < bd then best, bd = {g, t}, d end
            end
        end
        if best then V[best[1]].tier, set = best[2], {[best[1]] = true} else set = {} end
    end
    pause()
    set = set or {}
    local member, inTier = {}, {}
    for g in pairs(set) do
        for _, e in ipairs(V[g] and V[g].tier or NONE) do
            -- Worked now only in reach: its enemies there at most two levels above, packs and pets counted, the quest
            -- itself at most upTo(c) (owner, 2026-12-16; live-audit 49). The rest of the tier waits for a later visit.
            if e.key[g] <= c.level + REACH and e.level <= c.level + upTo(c) then
                member[e.q], inTier[e.q .. ':' .. g] = true, true
                for ch in pairs(e.chain) do member[ch] = true end
            end
        end
    end
    -- Ready hand-ins, and deliveries with no Grove in reach, ride along. A giver standing in a Grove still to come is
    -- met there, never as a stop of its own.
    local function insideOf(q)
        local w = c.where[q]
        local g = #w.pickup == 1 and G.inside[key(w.pickup[1])]
        if not g then return nil end
        for _, o in pairs(P) do if o.chain[q] and o.groves[g] then return nil end end
        return g
    end
    for q, e in pairs(P) do
        if e.ready or not next(e.groves) and e.offered and e.level <= c.level + REACH then
            local g = not e.held and insideOf(q)
            if not (g and V[g] and not set[g]) then member[q] = true end
        end
    end
    -- A helper and the quest it helps (Finding the Antidote for Need for a Cure) go on the loop together, with the
    -- other's Groves and the work in reach there: neither can be finished alone (live-audit 53).
    local more = {}
    for q, e in pairs(P) do
        for _, h in ipairs(e.holds or NONE) do
            if P[h] and (member[q] or member[h]) and P[q].level <= c.level + upTo(c) and P[h].level <= c.level + upTo(c) then
                for _, x in ipairs({q, h}) do
                    if not member[x] then
                        member[x] = true
                        for g in pairs(P[x].groves) do
                            inTier[x .. ':' .. g] = true
                            if not set[g] then set[g], more[g] = true, true end
                        end
                    end
                end
            end
        end
    end
    for g in pairs(more) do
        for _, e in ipairs(V[g] and V[g].tier or NONE) do
            if e.key[g] <= c.level + REACH and e.level <= c.level + upTo(c) then
                member[e.q], inTier[e.q .. ':' .. g] = true, true
                for ch in pairs(e.chain) do member[ch] = true end
            end
        end
    end
    -- A delivery with no Grove that opens with the loop's own hand-ins (Thunderhorn's Report, given at Bloodhoof Village
    -- for Wildmane Cleansing and handed in at Thunder Bluff): on the loop too, so its hand-in rides on the loop's way
    -- instead of a second trip (live-audit 47, Mulgore). Not one that opens more here: a hand-in and the pickup it opens
    -- at one spot are two stops of a loop, and a Grove its chain leads to would be visited first (Report to Thomas, then
    -- Bounty on Murlocs; Young Lovers, then Speak with Gramma in Elwynn). The next loop starts from its hand-in.
    -- And only given and handed in where the loop hands something in already: never a stop of its own.
    local opensMore = {}   -- a quest before another one
    for _, o in pairs(P) do for ch in pairs(o.chain) do opensMore[ch] = true end end
    local function handedInAt(spots)
        for m in pairs(member) do
            for _, a in ipairs(c.where[m].turnin) do
                for _, b in ipairs(spots) do if a.mapID == b.mapID and c.dist(a, b) <= HUB then return true end end
            end
        end
        return false
    end
    local rides = {}
    for q, e in pairs(P) do
        if not member[q] and not opensMore[q] and not e.held and not next(e.groves) and next(e.chain) and not e.holds
            and e.min <= c.level and e.level <= c.level + upTo(c) then
            local chainOn = true
            for ch in pairs(e.chain) do chainOn = chainOn and member[ch] == true end
            if chainOn and handedInAt(c.where[q].pickup) and handedInAt(c.where[q].turnin) then rides[#rides + 1] = q end
        end
    end
    for _, q in ipairs(rides) do member[q] = true end
    local needed = {}
    for q in pairs(member) do for ch in pairs(P[q].chain) do needed[ch] = true end end
    -- A hand-in in a Capital is on the loop only when the loop goes there anyway: a quest that must be handed in to open
    -- one of the loop's own. Then everything finished by then is handed in there too.
    local capital = {}
    for q in pairs(needed) do
        local off = c.where[q].turnin[1] ~= nil
        for _, p in ipairs(c.where[q].turnin) do if p.mapID == c.map then off = false end end
        if off then for _, p in ipairs(c.where[q].turnin) do capital[p.mapID] = true end end
    end
    -- A Capital the loop goes to for a pickup (Serpentbloom in Thunder Bluff, worked in the Barrens), or for a timed
    -- quest held (its clock runs): one straight trip there, and everything handed in there rides along (owner,
    -- live-audit 38).
    for q in pairs(member) do
        local e, here = P[q], false
        if e.held and A.TIMED[q] then for _, p in ipairs(c.where[q].turnin) do capital[p.mapID] = true end end
        -- A timed quest on offer handed in at a Capital: the loop goes there for it, its clock planned (Need for a Cure:
        -- taken in Orgrimmar before its Grove, hard rule 2). A straight one (Zamah) is its own straight trip there (owner,
        -- live-audit 38, option A: Zamah, class training and the Capital's quests for the Groves ahead on one trip).
        if e.offered and not e.held and A.TIMED[q] then
            for _, p in ipairs(c.where[q].turnin) do if p.mapID ~= c.map then capital[p.mapID] = true end end
        end
        if e.offered and not e.held then
            for _, p in ipairs(c.where[q].pickup) do here = here or p.mapID == c.map end
            if not here then for _, p in ipairs(c.where[q].pickup) do capital[p.mapID] = true end end
        end
    end
    -- A straight trip (Zamah) goes there before the Groves: a quest still to be worked can't be handed in on it, so it
    -- waits for a later visit; only what is ready by then rides along.
    local straight = {}
    for q in pairs(member) do
        local e, t = P[q], A.TIMED[q]
        if t and t.straight and (e.held or e.offered) then
            for _, p in ipairs(c.where[q].turnin) do if p.mapID ~= c.map then straight[p.mapID] = true end end
        end
    end
    local list = {}
    for q in pairs(member) do
        local e, w = P[q], c.where[q]
        local work, ids = {}, {}
        for g in pairs(e.groves) do
            if set[g] and (inTier[q .. ':' .. g] or needed[q] and not e.before[g]) then work[#work + 1], ids[#ids + 1] = G.list[g].at, g end
        end
        local whole = #work == size(e.groves)
        local pre, direct = {}, {}
        for ch in pairs(e.chain) do pre[#pre + 1] = ch end
        sort(pre)
        for _, pr in ipairs((c.fact(q) or NONE).prerequisites or NONE) do if e.chain[pr.pre] then direct[#direct + 1] = pr.pre end end
        local turnin = {}
        local later = work[1] ~= nil and not (A.TIMED[q] and A.TIMED[q].straight)
        for _, p in ipairs(w.turnin) do
            if p.mapID == c.map or needed[q] or capital[p.mapID] and not (straight[p.mapID] and later) then turnin[#turnin + 1] = p end
        end
        -- A quest a helper waits on is taken at a stop of its own, even when its giver stands in a Grove: the helper
        -- is taken after it and worked there (Need for a Cure's giver by Finding the Antidote's Grove).
        local helped = false
        for x in pairs(member) do for _, h in ipairs(P[x].holds or NONE) do helped = helped or h == q end end
        local ig = not e.held and not helped and insideOf(q)
        -- A timed quest is taken only on a loop that hands it in: else its clock would run out on the way.
        if not (A.TIMED[q] and not e.held and not (whole and turnin[1])) then list[#list + 1] = {inside = ig and set[ig] and G.list[ig].at or nil, q = q, level = e.level, held = e.held, ready = e.ready,
            offered = e.offered, pickup = w.pickup, turnin = turnin, work = work, groves = ids, pre = pre, direct = direct[1] and direct or nil,
            needs = e.needs, holds = e.holds, helps = e.helps,
            nohand = not whole or not turnin[1]} end
    end
    sort(list, function(a, b) return a.q < b.q end)
    local groves = {}
    for g in pairs(set) do groves[#groves + 1] = G.list[g] end
    sort(groves, function(a, b) return a.k < b.k end)
    if list[1] then list.walled = walled end
    return list[1] and list or nil, groves, short
end

-- ------------------------------------------------ the walk
-- The order of a loop's places. quests: as A.Plan gives them, each {q, level, held, ready, offered, pickup, turnin, work,
-- pre, direct, inside, nohand}. room: free slots in the log. opts: {near = yd, timed = {q = {limit, goal}}, level}.
-- Nodes: each Hub or giver once for its pickups ('first': every hand-in ready by then too), each Grove once, and each Hub
-- once more for the hand-ins left ('last'). Every rule is a "comes after" edge; a follow-up joins only when its edges
-- leave no circle (the no-comeback rule). Returns {route = {nodes in order}, loop = {[q] = {p, groves, last}}} or nil.
local function build(start, quests, dist, room, opts, tight, quick)
    local nodes, after, loop = {}, {}, {}
    local function node(kind, at, yards)
        for i, n in ipairs(nodes) do if n.kind == kind and not n.straight and dist(n.at, at) <= yards then return i end end
        nodes[#nodes + 1] = {kind = kind, at = at}
        after[#nodes] = {}
        return #nodes
    end
    local function near(list)
        local best, bestD
        for _, p in ipairs(list) do
            local d = dist(start, p)
            if not bestD or d < bestD then best, bestD = p, d end
        end
        return best
    end
    -- Each pair: the first comes after the second.
    local function edges(list) for _, e in ipairs(list) do after[e[1]][e[2]] = (after[e[1]][e[2]] or 0) + 1 end end
    local function unedge(list)
        for _, e in ipairs(list) do
            local n = after[e[1]][e[2]] - 1
            after[e[1]][e[2]] = n > 0 and n or nil
        end
    end
    local function circle()
        local state = {}
        local function visit(i)
            if state[i] == 1 then return true end
            if state[i] == 2 then return false end
            state[i] = 1
            for b in pairs(after[i]) do if visit(b) then return true end end
            state[i] = 2
            return false
        end
        for i = 1, #nodes do if visit(i) then return true end end
        return false
    end
    local function pop(n) while #nodes > n do after[#nodes], nodes[#nodes] = nil, nil end end
    local function firsts(at)
        local out = {}
        for i, nd in ipairs(nodes) do if nd.kind == 'first' and not nd.straight and dist(nd.at, at) <= HUB then out[#out + 1] = i end end
        out[#out + 1] = 0   -- 0: one more visit to it
        return out
    end
    local function fresh(at)
        nodes[#nodes + 1] = {kind = 'first', at = at}
        after[#nodes] = {}
        return #nodes
    end
    local function rest(e, p, groves, list)
        if e.nohand then return nil end
        local last = node('last', near(e.turnin), HUB)
        for _, g in ipairs(groves) do list[#list + 1] = {last, g} end
        if p then list[#list + 1] = {last, p} end
        return last
    end
    local function add(e, followUp)
        if not followUp then
            local list, groves = {}, {}
            -- A straight timed quest is taken at a stop of its own, the last before its hand-in (Zamah).
            local t = opts.timed and opts.timed[e.q]
            local p = not e.held and (e.inside and node('grove', e.inside, 1) or t and t.straight and fresh(near(e.pickup))
                or node('first', near(e.pickup), HUB)) or nil
            if p and t and t.straight then nodes[p].straight = true end
            for _, g in ipairs(not e.ready and e.work or NONE) do
                local i = node('grove', g, 1)
                groves[#groves + 1] = i
                if p and p ~= i then list[#list + 1] = {i, p} end
            end
            local last = rest(e, p, groves, list)
            edges(list)
            loop[e.q] = {e = e, p = p, groves = groves, last = last}
            return true
        end
        local count0 = #nodes
        local stands = firsts(near(e.pickup))
        if e.inside then
            stands = {node('grove', e.inside, 1)}
            count0 = min(count0, #nodes)
        end
        for _, pc in ipairs(stands) do
            local p = pc > 0 and pc or fresh(near(e.pickup))
            local placed, good = {}, true
            for _, h in ipairs(e.holds or NONE) do
                local a = loop[h]
                if not a then good = false break end
                if a.p and a.p ~= p then
                    local list = {{p, a.p}}
                    edges(list)
                    if circle() then unedge(list) good = false break end
                    placed[#placed + 1] = list
                end
            end
            for _, pre in ipairs(e.direct or e.pre) do
                local a = loop[pre]
                -- A quest before it that this loop can't hand in: it can't be taken on this loop either.
                if not a or a.e.nohand then good = false break end
                do
                    local t, hit = near(a.e.turnin), false
                    -- The stop the follow-up is taken at comes first: handed in there, it adds no other stop to wait for.
                    local hands = firsts(t)
                    for i, hc in ipairs(hands) do
                        if hc == p and i > 1 then
                            table.remove(hands, i)
                            table.insert(hands, 1, p)
                            break
                        end
                    end
                    for _, hc in ipairs(hands) do
                        local n1 = #nodes
                        local h = hc > 0 and hc or fresh(t)
                        local list = {}
                        for _, g in ipairs(a.groves) do list[#list + 1] = {h, g} end
                        if a.p and a.p ~= h then list[#list + 1] = {h, a.p} end
                        if h ~= p then list[#list + 1] = {p, h} end
                        edges(list)
                        if circle() then
                            unedge(list)
                            pop(n1)
                        else
                            placed[#placed + 1], hit = list, h
                            break
                        end
                    end
                    if not hit then good = false break end
                    nodes[hit].opens = true
                end
            end
            if good then
                local list, groves = {}, {}
                for _, g in ipairs(e.work) do
                    local i = node('grove', g, 1)
                    groves[#groves + 1] = i
                    if i ~= p then list[#list + 1] = {i, p} end
                end
                local last = rest(e, p, groves, list)
                edges(list)
                if not circle() then
                    loop[e.q] = {e = e, p = p, groves = groves, last = last, followUp = true}
                    return true
                end
                unedge(list)
            end
            for _, l in ipairs(placed) do unedge(l) end
            pop(count0)
        end
        return false
    end
    -- Held first, then on offer lowest level first, then nearest.
    local offered, n = {}, 0
    for _, e in ipairs(quests) do
        if e.held then add(e) elseif e.offered then offered[#offered + 1] = e end
    end
    for _, e in ipairs(offered) do e.d = dist(start, near(e.pickup)) end
    sort(offered, function(a, b)
        if a.level ~= b.level then return a.level < b.level end
        if a.d ~= b.d then return a.d < b.d end
        return a.q < b.q
    end)
    for _, e in ipairs(offered) do
        if n < room and not tight[e.q] then
            n = n + 1
            add(e)
        elseif tight[e.q] then add(e) end
    end
    -- An item another quest's Grove gives: that Grove first.
    for _, l in pairs(loop) do
        for _, src in ipairs(l.e.needs or NONE) do
            local s = loop[src]
            for _, g in ipairs(s and l.groves or NONE) do
                for _, h in ipairs(s.groves) do
                    if g ~= h then
                        edges({{g, h}})
                        if circle() then unedge({{g, h}}) end
                    end
                end
            end
        end
    end
    -- Follow-ups, chain by chain: taken at a Hub, worked at Groves of the loop.
    local ids, again = {}, true
    for _, e in ipairs(quests) do if not e.held and not e.offered then ids[#ids + 1] = e end end
    sort(ids, function(a, b)
        if a.level ~= b.level then return a.level < b.level end
        return a.q < b.q
    end)
    while again do
        again = false
        for _, e in ipairs(ids) do
            if not loop[e.q] and (e.pre[1] or e.holds) then
                local unlocked = true
                for _, pre in ipairs(e.pre) do if not loop[pre] then unlocked = false end end
                for _, h in ipairs(e.holds or NONE) do if not loop[h] then unlocked = false end end
                if unlocked and add(e, true) then n, again = n + 1, true end
            end
        end
        pause()
    end
    -- A helper is handed in before the quest it helps is worked on or handed in (its item comes from that hand-in).
    for _, l in pairs(loop) do
        for _, h in ipairs(l.last and l.e.helps or NONE) do
            local a = loop[h]
            if a then
                local list = {}
                for _, g in ipairs(a.groves) do if g ~= l.last then list[#list + 1] = {g, l.last} end end
                if a.last and a.last ~= l.last then list[#list + 1] = {a.last, l.last} end
                for _, pair in ipairs(list) do
                    edges({pair})
                    if circle() then unedge({pair}) end
                end
            end
        end
    end
    -- A ready hand-in at the Hub the player stands in that shares the stop closing the loop (another quest handed in
    -- there after its Groves): handed in on a stop of its own there, now (hard rule 4).
    if opts.near and not next(tight) then
        local ids = {}
        for q in pairs(loop) do ids[#ids + 1] = q end
        sort(ids)
        for _, q in ipairs(ids) do
            local l = loop[q]
            if l.e.ready and l.last and nodes[l.last].kind == 'last' and dist(start, nodes[l.last].at) <= opts.near then
                local f = node('first', nodes[l.last].at, HUB)
                nodes[f].opens = true
                l.last = f
            end
        end
    end
    local count = #nodes
    -- A straight timed quest is handed in at the loop's pickup stop in that place when it has one (Zamah with
    -- Serpentbloom in Thunder Bluff, before Serpentbloom's Grove; build plan rule 16). The walk keeps Groves out from
    -- between (cost).
    for _, l in pairs(loop) do
        local t = opts.timed and opts.timed[l.e.q]
        if t and t.straight and l.p and l.last then
            for i, nd in ipairs(nodes) do
                if i ~= l.p and nd.kind == 'first' and not nd.straight and dist(nd.at, nodes[l.last].at) <= HUB then
                    unedge({{l.last, l.p}})
                    edges({{i, l.p}})
                    if circle() then
                        unedge({{i, l.p}})
                        edges({{l.last, l.p}})
                    else
                        l.last = i
                        break
                    end
                end
            end
        end
    end
    -- Every pickup a short walk from the start comes before the first Grove, unless the log is short: then the free
    -- slots decide the order instead. Not before the Grove the player stands in: leaving it for a pickup would mean
    -- coming back to it (hard rule 1; Elwynn, Goldshire 390 yd from the Stonefield Grove).
    -- So do a ready hand-in there and the follow-up it opens there: leaving the Hub the player stands in without them
    -- would mean coming back (hard rule 4; live-audit 37's hand-ins a minute away).
    if opts.near and not next(tight) then
        local ids = {}
        for q in pairs(loop) do ids[#ids + 1] = q end
        sort(ids)
        -- Not a follow-up whose quest before it is handed in away from the start: it can't be taken until then (live-audit
        -- 47, Elwynn: Bounty on Murlocs at Guard Thomas, open only once Deliver Thomas' Report is handed in at Goldshire,
        -- held every Grove back, so the walk went Goldshire, Guard Thomas, Grove 52.5,59.1, Tower of Azora).
        local function takenHere(l)
            if not l.followUp then return true end
            for _, pre in ipairs(l.e.direct or l.e.pre) do
                local a = loop[pre]
                if a and a.last and dist(start, nodes[a.last].at) > opts.near then return false end
            end
            return true
        end
        for _, q in ipairs(ids) do
            local l = loop[q]
            for _, n in ipairs({takenHere(l) and l.p or 0, l.e.ready and l.last or 0}) do
                if n > 0 and nodes[n].kind ~= 'grove' and dist(start, nodes[n].at) <= opts.near then
                    for i, nd in ipairs(nodes) do
                        -- A pickup waits for the Grove the player stands in; so does a ready hand-in, unless the player
                        -- stands at its Hub (live-audit 53: Book Return's hand-in at Goldshire, 390 yd off, made the
                        -- player leave the Fargodeep Grove and come back).
                        if nd.kind == 'grove' and (n == l.last and dist(start, nodes[n].at) <= HUB or dist(start, nd.at) > SAME_GROVE) then
                            edges({{i, n}})
                            if circle() then unedge({{i, n}}) end
                        end
                    end
                end
            end
        end
    end
    -- A Grove whose quests are on average more than one level above the player comes after every pickup at the
    -- player's level (live-audit 38, leaving the Valley of Trials: Razor Hill's 6-7 quests before Kolkar Crag's 8s).
    if opts.level then
        local sum, num = {}, {}
        for _, l in pairs(loop) do
            for _, g in ipairs(l.groves) do sum[g], num[g] = (sum[g] or 0) + l.e.level, (num[g] or 0) + 1 end
        end
        for g, s in pairs(sum) do
            if s / num[g] > opts.level + 1 then
                for _, l in pairs(loop) do
                    if not l.followUp and l.p and nodes[l.p].kind == 'first' and l.e.offered and l.e.level <= opts.level + 1 then
                        edges({{g, l.p}})
                        if circle() then unedge({{g, l.p}}) end
                    end
                end
            end
        end
    end
    local m, from = {}, {}
    for i = 1, count do
        m[i], from[i] = {}, dist(start, nodes[i].at)
        for j = 1, count do m[i][j] = j < i and m[j][i] or dist(nodes[i].at, nodes[j].at) end
    end
    pause()
    -- A 'first' node with nothing to pick up is only a pass: needed when it opens a follow-up; a 'last' node only while
    -- a hand-in is left after the 'first' one.
    local picks, hands, all = {}, {}, {}
    for _, l in pairs(loop) do
        all[#all + 1] = l
        if l.p then picks[l.p] = true end
        if l.last then
            hands[l.last] = hands[l.last] or {}
            table.insert(hands[l.last], l)
        end
    end
    sort(all, function(a, b) return a.e.q < b.e.q end)
    for i, nd in ipairs(nodes) do
        nd.needed, nd.hands, nd.same = nd.kind == 'grove' or picks[i] or nd.opens or false, hands[i], {}
        for k, o in ipairs(nodes) do if o.kind == 'first' and dist(o.at, nd.at) <= HUB then nd.same[#nd.same + 1] = k end end
    end
    -- The log along an order: at each stop hand in what is ready, then take what is given there.
    local function fits(order, upto)
        local free, pos, handed = room, {}, {}
        for i = 1, upto or #order do
            local v = order[i]
            pos[v] = i
            local nd = nodes[v]
            if nd.kind == 'grove' then
                for _, l in ipairs(all) do if l.p == v then free = free - 1 end end
                if free < 0 then return false end
            else
                local function hand()
                    for _, l in ipairs(all) do
                        if not handed[l] and l.last and (l.last == v or nd.needed and dist(nodes[l.last].at, nd.at) <= HUB) and (not l.p or pos[l.p]) then
                            local ready = true
                            for _, g in ipairs(l.groves) do if not pos[g] then ready = false end end
                            if ready then handed[l], free = true, free + 1 end
                        end
                    end
                end
                pos[v] = nil
                hand()
                pos[v] = i
                for _, l in ipairs(all) do if l.p == v then free = free - 1 end end
                if free < 0 then return false end
                hand()
            end
        end
        return true
    end
    -- A Grove's level: the average of the quests worked there ("most of the quests").
    local gl, gn = {}, {}
    for _, l in ipairs(all) do
        for _, g in ipairs(l.groves) do gl[g], gn[g] = (gl[g] or 0) + l.e.level, (gn[g] or 0) + 1 end
    end
    for g, s in pairs(gl) do gl[g] = s / gn[g] end
    local picksDue = 0
    for _, l in ipairs(all) do if l.p then picksDue = picksDue + 1 end end
    local counted = picksDue > room
    local timed = {}
    for _, l in ipairs(all) do
        local t = opts.timed and opts.timed[l.e.q]
        if t and l.last then timed[#timed + 1] = {l = l, goal = t.goal, straight = t.straight} end
    end
    local at = {}
    local function cost(order)
        for i, v in ipairs(order) do at[v] = i end
        for i, v in ipairs(order) do for b in pairs(after[v]) do if at[b] > i then return huge end end end
        local total, prev = 0, nil
        for _, v in ipairs(order) do
            local nd = nodes[v]
            local use = nd.needed
            if nd.kind == 'last' then
                use = false
                for _, l in ipairs(nd.hands or NONE) do
                    local first = l.p and at[l.p] or 0
                    for _, g in ipairs(l.groves) do if at[g] > first then first = at[g] end end
                    local passed = false
                    for _, k in ipairs(nd.same) do if nodes[k].needed and at[k] >= first then passed = true break end end
                    if not passed then use = true break end
                end
            end
            nd.use = use
            if use then
                total = total + (prev and m[prev][v] or from[v])
                prev = v
            end
        end
        if counted and not fits(order) then return huge end
        -- Lower Groves first (owner, 2026-12-16: "What matters is the order in which you complete them").
        local seen = {}
        for _, v in ipairs(order) do
            if nodes[v].use and gl[v] then
                for _, h in ipairs(seen) do if gl[h] - gl[v] >= LOW_STEP then total = total + (gl[h] - gl[v]) * LOW_FIRST end end
                seen[#seen + 1] = v
            end
        end
        -- A timed quest: from taking it to handing it in, walking and fighting; every second past the goal costs 50 yd.
        for _, t in ipairs(timed) do
            local l, T, on, prev2 = t.l, 0, not t.l.p, nil
            for _, v in ipairs(order) do
                local nd = nodes[v]
                if nd.use then
                    if on then T = T + (prev2 and m[prev2][v] or from[v]) / A_SECOND end
                    if on and v == l.last then break end
                    if v == l.p then on = true end
                    if on and nd.kind == 'grove' then
                        for _, o in ipairs(all) do for _, g in ipairs(o.groves) do if g == v then T = T + FIGHT_SECONDS end end end
                        if t.straight then total = total + STRAIGHT end
                    elseif on and t.straight and v ~= l.p and dist(nd.at, nodes[l.last].at) > HUB then
                        -- Straight: no stop at all on the way, only those in the Capital it is handed in at.
                        total = total + STRAIGHT
                    end
                    prev2 = v
                end
            end
            total = total + max(0, T - t.goal) * 50
        end
        return total
    end
    local order, used = {}, {}
    while #order < count do
        local last, best, bestT = order[#order], nil, huge
        for j = 1, count do
            if not used[j] then
                local ready = true
                for b in pairs(after[j]) do if not used[b] then ready = false break end end
                local t = last and m[last][j] or from[j]
                if not nodes[j].needed and nodes[j].kind == 'first' then t = 0 end
                if ready and t < bestT and counted then
                    order[#order + 1] = j
                    ready = fits(order)
                    order[#order] = nil
                end
                if ready and t < bestT then best, bestT = j, t end
            end
        end
        if not best then return nil end
        order[#order + 1], used[best] = best, true
    end
    pause()
    local total = cost(order)
    -- A straight trip, quick builds included: its hand-in straight after its pickup, or its pickup straight before its
    -- hand-in (the greedy walk takes Zamah at the Crossroads and leaves Thunder Bluff for last).
    for _, tq in ipairs(timed) do
        local l = tq.l
        if tq.straight and l.p and l.last then
            for _, move in ipairs({{l.last, l.p, 1}, {l.p, l.last, 0}}) do
                local try = {}
                for _, v in ipairs(order) do if v ~= move[1] then try[#try + 1] = v end end
                for x, v in ipairs(try) do if v == move[2] then table.insert(try, x + move[3], move[1]) break end end
                local cc = cost(try)
                if cc + 0.01 < total then order, total = try, cc end
            end
        end
    end
    for _ = 1, quick and 0 or ROUNDS do
        local improved = false
        -- Move a run of one to three places elsewhere.
        for len = 1, 3 do
            for i = 1, count - len + 1 do
                for k = 0, count - len do
                    if k ~= i - 1 then
                        local others, run, try = {}, {}, {}
                        for x, v in ipairs(order) do if x >= i and x < i + len then run[#run + 1] = v else others[#others + 1] = v end end
                        for x = 0, #others do
                            if x > 0 then try[#try + 1] = others[x] end
                            if x == k then for _, v in ipairs(run) do try[#try + 1] = v end end
                        end
                        local cc = cost(try)
                        if cc + 0.01 < total then order, total, improved = try, cc, true end
                    end
                end
                pause()
            end
        end
        -- Turn a stretch round.
        for i = 1, count - 1 do
            for k = i + 1, count do
                local try = {}
                for x = 1, count do try[x] = x >= i and x <= k and order[i + k - x] or order[x] end
                local cc = cost(try)
                if cc + 0.01 < total then order, total, improved = try, cc, true end
            end
            pause()
        end
        if not improved then break end
    end
    cost(order)
    local route = {}
    for _, v in ipairs(order) do if nodes[v].use then route[#route + 1] = nodes[v] end end
    for _, l in ipairs(all) do
        l.p = l.p and nodes[l.p]
        l.last = l.last and nodes[l.last]
        for i, g in ipairs(l.groves) do l.groves[i] = nodes[g] end
    end
    return {route = route, loop = loop, total = total}
end

-- The loop now: A.Plan's Groves in A.Order's walk. A Grove whose follow-up can't join the walk (the quest before it isn't
-- handed in on this loop) waits for a later loop, so it is still visited once with all its work.
function A.Make(c, G, start, room, opts)
    local skip, made, list, passed = {}, nil, nil, {}
    -- c.passed: spots of Groves this loop has left (a level gained on the way): not gone back to now.
    for g, gr in pairs(G.list) do
        for _, p in ipairs(c.passed or NONE) do if c.dist(p, gr.at) <= SAME_GROVE then passed[g] = true end end
    end
    for _ = 1, 4 do
        list = A.Plan(c, G, skip, passed)
        if not list then return nil end
        made = A.Order(start, list, c.dist, room, opts)
        if not made then return nil end
        -- A loop in a walled-off starting area (walledOnly): RingPlan sends nothing outside first. Its Groves never
        -- wait for a follow-up that can't join (the wait would be outside): worked now, visited again for the follow-up
        -- (Deathknell: The Scarlet Crusade now, The Red Messenger after).
        made.walled = list.walled
        if made.walled then break end
        local more = false
        for _, e in ipairs(list) do
            if not made.loop[e.q] and not e.held and not e.offered then
                for _, g in ipairs(e.groves) do if not skip[g] then skip[g], more = true, true end end
            end
        end
        if not more then break end
    end
    return made, list
end

-- The free slots are filled first; then one more quest at a time, lowest level first, is kept while an order still exists
-- that never overfills the log (a hand-in on the way makes room for a later pickup).
function A.Order(start, quests, dist, room, opts)
    opts = opts or NONE
    for _, e in ipairs(quests) do e.d = e.d or 0 end
    local best = build(start, quests, dist, room, opts, {}, true)
    if not best then return nil end
    local waiting = {}
    for _, e in ipairs(quests) do if e.offered and not best.loop[e.q] then waiting[#waiting + 1] = e end end
    sort(waiting, function(a, b)
        if a.level ~= b.level then return a.level < b.level end
        if a.d ~= b.d then return a.d < b.d end
        return a.q < b.q
    end)
    local tight, tries = {}, 0
    for _, e in ipairs(waiting) do
        if tries >= FIT_TRIES then break end
        tight[e.q], tries = true, tries + 1
        if not build(start, quests, dist, room, opts, tight, true) then tight[e.q] = nil end
    end
    return build(start, quests, dist, room, opts, tight, opts.quick or false)
end

return A
