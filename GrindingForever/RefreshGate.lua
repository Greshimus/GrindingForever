-- Grinding Forever: when a game event needs the plan worked out again, and when redrawing the step list is enough.
-- Working the plan out again takes 50-180 ms in one frame, a visible freeze. Kills, loot, money and subzones fire
-- events constantly while questing but rarely change the plan, so those only redraw the step list (each row reads its
-- quest's progress live) unless they finish an objective or a quest, or bring the bags to low or full. During combat
-- the plan is never worked out again; the player sees the redrawn list and the plan catches up once combat ends.
local _, ns = ...
local G = {}
ns.RefreshGate = G

-- Events that usually move a counter without changing the plan. Every other event the runtime watches always plans.
G.light = {
    QUEST_LOG_UPDATE = true, UNIT_QUEST_LOG_CHANGED = true, BAG_UPDATE_DELAYED = true,
    PLAYER_MONEY = true, ZONE_CHANGED = true, UNIT_SPELLCAST_SUCCEEDED = true,
}
-- QuestPlan's LOW_BAG_SLOTS: at or under this many free spaces the plan weighs a bag trip.
G.LOW_BAG_SLOTS = 4

local type, tostring, ipairs, sort, concat, min = type, tostring, ipairs, table.sort, table.concat, math.min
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
-- One quest's part of the signature: its id, whether it is ready to hand in, and which objectives are finished. A quest
-- outside the trip under way also counts each kill or item, because questing elsewhere lets go of the trip (QuestPlan's
-- questedElsewhere).
local function questMark(log, id, trip)
    local marks = {tostring(id), call(log.IsComplete or IsQuestComplete, id) and 'R' or '-'}
    local counted = not (trip and trip[id])
    local objectives = call(log.GetQuestObjectives, id)
    for _, o in ipairs(type(objectives) == 'table' and objectives or {}) do
        marks[#marks + 1] = type(o) == 'table' and o.finished and '1' or '0'
        if counted and type(o) == 'table' then marks[#marks + 1] = tostring(number(o.numFulfilled) or 0) .. ';' end
    end
    return concat(marks)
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

-- What a light event can change in the plan, as one string: quests in the log, their finished objectives, bag state.
-- trip is the quest set of the trip under way ({[questID] = true}); without one, every count matters.
function G.Signature(trip)
    local log = C_QuestLog or {}
    local parts = {}
    local count = number(call(log.GetNumQuestLogEntries or GetNumQuestLogEntries)) or 0
    for index = 1, min(count, 200) do
        local id = questID(log, index)
        if id then parts[#parts + 1] = questMark(log, id, trip) end
    end
    sort(parts)
    parts[#parts + 1] = bagMark()
    return concat(parts, ',')
end

local pending, last = true, nil
-- Called for every event the runtime refreshes on.
function G.Note(event)
    if not G.light[event] then pending = true end
end
-- 'plan' works the plan out again; 'redraw' only redraws the step list; 'defer' redraws now and plans when combat
-- ends. A bag trip under way always plans, since which items fill the bags decides its stops.
function G.Decide(signature, inCombat, bagRun)
    local changed = pending or bagRun or signature ~= last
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
-- Back to the starting state (tests, and a fresh login).
function G.Reset()
    pending, last = true, nil
end
