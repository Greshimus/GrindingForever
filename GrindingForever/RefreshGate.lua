-- Grinding Forever: when a game event needs the plan worked out again, and when redrawing the step list is enough.
-- Working the plan out again takes 50-180 ms in one frame, a visible freeze. Kills, loot, money and subzones fire
-- events constantly while questing but rarely change the plan, so those only redraw the step list (each row reads its
-- quest's progress live) unless they finish an objective or a quest, or bring the bags to low or full. A count going
-- up (4/10 to 5/10) never plans, on the trip under way or not (live-audit 25). During combat the plan is never worked
-- out again; the player sees the redrawn list and the plan catches up once combat ends.
local _, ns = ...
local G = {}
ns.RefreshGate = G

-- Events that usually move a counter without changing the plan. Every other event the runtime watches always plans,
-- except the quest giver and vendor windows below.
G.light = {
    QUEST_LOG_UPDATE = true, UNIT_QUEST_LOG_CHANGED = true, BAG_UPDATE_DELAYED = true,
    PLAYER_MONEY = true, ZONE_CHANGED = true, UNIT_SPELLCAST_SUCCEEDED = true,
    -- Mostly weapon skill-ups in combat; profession, riding and class-skill ranks are in the signature (skillMark).
    SKILL_LINES_CHANGED = true,
    -- Reputation points; a standing changing level is in the signature (factionMark). Every Goal standing is a
    -- standing level, so reaching one is a level change too.
    UPDATE_FACTION = true,
}
-- Quest giver and vendor windows (live-audit 25): just looking plans nothing. Closing one plans only if, while it was
-- open, money changed or the bags changed (an item bought, sold or bought back). A quest taken plans by itself
-- (QUEST_ACCEPTED). Quest text has no close event GF watches, so it only looks. Trainers and trade-skill windows still
-- plan on every event: learning a recipe or skill changes the plan. The quest giver and the vendor are kept apart:
-- "browse your goods" opens the vendor as the quest giver closes, in either order.
-- Each event: {window, 'open' | 'close' | 'look'}.
G.window = {
    GOSSIP_SHOW = {'gossip', 'open'}, GOSSIP_CLOSED = {'gossip', 'close'},
    MERCHANT_SHOW = {'merchant', 'open'}, MERCHANT_UPDATE = {'merchant', 'open'}, MERCHANT_CLOSED = {'merchant', 'close'},
    QUEST_DETAIL = {'quest', 'look'},
}
-- Events that mean money or the bags changed while a window was open.
G.windowChangeEvents = {PLAYER_MONEY = true, BAG_UPDATE_DELAYED = true}
-- QuestPlan's LOW_BAG_SLOTS: at or under this many free spaces the plan weighs a bag trip.
G.LOW_BAG_SLOTS = 4

local type, tostring, ipairs, pairs, sort, concat, min = type, tostring, ipairs, pairs, table.sort, table.concat, math.min
local function call(fn, ...)
    local E = ns.Forever
    if E and E.Call then return E.Call(fn, ...) end
    if type(fn) == 'function' then return fn(...) end
end
local function number(v)
    local E = ns.Forever
    if E and E.Public and not E.Public(v) then return nil end
    return type(v) == 'number' and v or nil
end

local function questID(log, index)
    local q = call(log.GetInfo, index)
    if type(q) == 'table' then return not q.isHeader and number(q.questID) or nil end
    local _, _, _, header, _, _, _, id = call(GetQuestLogTitle, index)
    return not header and number(id) or nil
end
-- One quest's part of the signature: its id, whether it is ready to hand in, and which objectives are finished. Kills
-- and items are left out for every quest (live-audit 25): a count going up only redraws, and questing away from the
-- trip (QuestPlan's questedElsewhere) is seen at the next plan. During a bag trip (started), a trip quest also marks
-- whether each objective has anything yet: its first item takes a bag space, which decides whether the hand-in frees
-- any (QuestPlan's spacesFreed). The second value is every count, for the performance capture's skipped-plan counter.
local function questMark(log, id, trip, started)
    local marks, counts = {tostring(id), call(log.IsComplete or IsQuestComplete, id) and 'R' or '-'}, {tostring(id)}
    local tripQuest = trip and trip[id]
    local objectives = call(log.GetQuestObjectives, id)
    for _, o in ipairs(type(objectives) == 'table' and objectives or {}) do
        marks[#marks + 1] = type(o) == 'table' and o.finished and '1' or '0'
        local have = type(o) == 'table' and number(o.numFulfilled) or 0
        counts[#counts + 1] = tostring(have)
        if started and tripQuest then marks[#marks + 1] = have > 0 and '+' or '.' end
    end
    return concat(marks), concat(counts, ';')
end
local function bagMark()
    local numFree = C_Container and C_Container.GetContainerNumFreeSlots or GetContainerNumFreeSlots
    local free, valid = 0, false
    for bag = 0, NUM_BAG_SLOTS or 4 do
        local n, family = call(numFree, bag)
        n, family = number(n), number(family)
        if n then
            valid = true
            if not family or family == 0 then free = free + n end
        end
    end
    if not valid then return 'bags?' end
    return free == 0 and 'full' or free <= G.LOW_BAG_SLOTS and 'low' or 'ok'
end
-- Skill ranks the plan reads: every skill line except those under the Weapon Skills header (weapons and Defense), which
-- nothing in the plan looks at. Read through whichever skill API the client has, like Main.lua's E.Snapshot.
local function skillMark()
    local marks, weapons = {}, false
    local api = C_SkillInfo
    local function line(name, header, rank)
        if type(name) ~= 'string' then return end
        if header then weapons = name:find('Weapon') ~= nil return end
        if not weapons then marks[#marks + 1] = name .. ':' .. tostring(number(rank) or 0) end
    end
    if api and type(api.GetNumSkillLines) == 'function' and type(api.GetSkillLineInfo) == 'function' then
        for i = 1, min(number(call(api.GetNumSkillLines)) or 0, 500) do
            local v = call(api.GetSkillLineInfo, i)
            if type(v) == 'table' then line(v.name, v.isHeader, v.rank) end
        end
    else
        for i = 1, min(number(call(GetNumSkillLines)) or 0, 500) do
            local name, header, _, rank = call(GetSkillLineInfo, i)
            line(name, header, rank)
        end
    end
    sort(marks)
    return concat(marks, ';')
end

-- Standing levels (Neutral, Friendly, Honored...) last seen, by faction. The reputation list leaves out the factions
-- under a collapsed header, so a faction keeps its last seen level while hidden, and only a level that differs from it
-- counts. A faction seen for the first time is not a change. standingChanges counts the level changes seen since
-- loading. Reading the mark records what it saw, so only the runtime's one G.Signature call per batch may read it.
local standings, standingChanges = {}, 0
local function factionMark()
    for i = 1, min(number(call(GetNumFactions)) or 0, 300) do
        local name, _, standing, _, _, _, _, _, header, _, hasRep, _, _, id = call(GetFactionInfo, i)
        standing = number(standing)
        local key = number(id) or (type(name) == 'string' and name)
        if key and standing and (not header or hasRep) then
            if standings[key] and standings[key] ~= standing then standingChanges = standingChanges + 1 end
            standings[key] = standing
        end
    end
    return 'rep' .. standingChanges
end

-- What a light event can change in the plan, as one string: quests in the log, their finished objectives, bag state,
-- skill ranks other than weapons, reputation standing levels.
-- trip is the quest set of the trip under way ({[questID] = true}). During a bag trip (bagRun) a trip quest's objective
-- going from nothing to something also counts (see questMark); kills, more of an item already carried, and free spaces
-- within low or full do not change which hand-ins free space.
-- The second value is every objective count; nothing plans on it (the performance capture counts the redraws it caused).
function G.Signature(trip, bagRun)
    local log = C_QuestLog or {}
    local parts, counts = {}, {}
    local count = number(call(log.GetNumQuestLogEntries or GetNumQuestLogEntries)) or 0
    for index = 1, min(count, 200) do
        local id = questID(log, index)
        if id then parts[#parts + 1], counts[#counts + 1] = questMark(log, id, trip, bagRun) end
    end
    sort(parts)
    sort(counts)
    parts[#parts + 1] = bagMark()
    parts[#parts + 1] = skillMark()
    parts[#parts + 1] = factionMark()
    return concat(parts, ','), concat(counts, ',')
end

local pending, last = true, nil
-- Open quest giver and vendor windows: {[window] = false (open, nothing changed yet) or true (money or bags changed)}.
local openWindows = {}
-- A window just closed with nothing changed: the server's coin and bag update for a sale or purchase made just before
-- closing (Esc, walking away) can arrive after the close. Until this many batches have passed, it still plans.
G.CLOSE_GRACE_BATCHES = 2
local justClosed = {}
-- Called for every event the runtime refreshes on. Returns true when the event makes this batch plan.
function G.Note(event)
    local window = G.window[event]
    if window then
        local name, kind = window[1], window[2]
        if kind == 'open' then openWindows[name] = openWindows[name] or false; justClosed[name] = nil
        elseif kind == 'close' then
            local was = openWindows[name]
            openWindows[name] = nil
            if was == true then pending = true; return true end
            if was == false then justClosed[name] = G.CLOSE_GRACE_BATCHES end
        end
    elseif G.windowChangeEvents[event] and (next(openWindows) or next(justClosed)) then
        -- A window still open takes the change (the vendor opened from a quest giver's "browse your goods").
        if next(openWindows) then for name in pairs(openWindows) do openWindows[name] = true end
        else justClosed = {}; pending = true; return true end
    elseif not G.light[event] then pending = true; return true end
    return false
end
-- 'plan' works the plan out again; 'redraw' only redraws the step list; 'defer' redraws now and plans when combat
-- ends. A bag trip under way is covered by its own signature (G.Signature(trip, true)); bagRun is kept for callers.
function G.Decide(signature, inCombat, bagRun)
    for name, left in pairs(justClosed) do justClosed[name] = left > 1 and left - 1 or nil end
    local changed = pending or signature ~= last
    pending, last = false, signature
    if not changed then return 'redraw' end
    return inCombat and 'defer' or 'plan'
end
-- Group, rest, combat, death and buff changes reach the plan only through its reminder rows (Main.lua
-- E.EnhancementReminders: food, camp, sleeping bag). Which reminders show, and whose sleeping bag, is what matters;
-- the food and camp wording follows from bags and the camp plan, which other events already cover.
function G.ReminderMark(reminders)
    if type(reminders) ~= 'table' then return '' end
    return (reminders.food and 'F' or '-') .. (reminders.camp and 'C' or '-') .. tostring(reminders.sleep or '-')
end
-- Walking about. The plan loop used to work the whole plan out again every 30 seconds once the character had moved at
-- all (a 0.1-0.6 s freeze every half minute while travelling). Within this many yards of where the plan was made,
-- the step list is only redrawn; past it, or on another map, the plan is worked out again.
G.REPLAN_YARDS = 300
-- 'same' (not moved), 'near' (redraw only) or 'far' (plan). distance(a, b) gives yards, or nil when they can't be
-- compared (another continent, no position).
-- waitForPosition: the game gives no position for a moment, or in some caves, outside an instance (the plan then uses
-- the last one it had, Main.lua E.PlanPosition). Losing it is not a move; the next readable one is compared.
function G.Moved(from, to, distance, waitForPosition)
    if from and not to and waitForPosition then return 'same' end
    if not from or not to then return (from == nil and to == nil) and 'same' or 'far' end
    if from.mapID ~= to.mapID then return 'far' end
    if from.x == to.x and from.y == to.y then return 'same' end
    local yards = distance and distance(from, to)
    if type(yards) ~= 'number' then return 'far' end
    return yards >= G.REPLAN_YARDS and 'far' or 'near'
end
-- The recipe-vendor check (every 2 s while moving) works out every buyable recipe's vendors from scratch, about 20 ms.
-- Its answer (which vendor to go to for each recipe) only changes when some vendor crosses one of the distances it
-- tests (the 650-yard search radius, the 900 yards that release a skipped vendor). The same vendor coming closer, even
-- inside the 150-yard "nearby" mark, is no change (live-audit 25). Margin is how far the character can walk
-- before any vendor in yards ({[vendor] = yards or false}) could cross any of edges; until then the check can be skipped.
-- With within, two vendors both inside that distance could also swap which is nearer (the step names the nearest), so
-- the margin is also at most half the gap between any two of them. Vendors at exactly the same distance are taken as
-- the same spot (one vendor listed under several recipes).
function G.Margin(yards, edges, within)
    local margin = math.huge
    local inside = {}
    for _, d in pairs(yards or {}) do
        if type(d) == 'number' then
            for _, edge in ipairs(edges) do
                local gap = d - edge
                if gap < 0 then gap = -gap end
                if gap < margin then margin = gap end
            end
            if within and d <= within then inside[#inside + 1] = d end
        end
    end
    sort(inside)
    for i = 2, #inside do
        local half = (inside[i] - inside[i - 1]) / 2
        if half > 0 and half < margin then margin = half end
    end
    return margin
end
-- Back to the starting state (tests, and a fresh login).
function G.Reset()
    pending, last = true, nil
    openWindows, justClosed = {}, {}
    standings, standingChanges = {}, 0
end
