-- Turn-in errands (repeatables ticket 03, ADR 0004): on a Zone ring, a buff or experience/gold repeatable whose items
-- are all in the bags shows as one line under the current step when its NPC (or object) is in reach: in the Hub the
-- player stands in, or along the way to the current step's Stop, as a Wayside node is. "Mangletooth, 15 yd ahead:
-- Agamaggan's Strength (+4 more)".
-- - Which turn-ins: GF's repeatables list (RepeatableData.lua), so left-out quests never show. Reputation and currency
--   turn-ins wait for Wanted rewards (ticket 05). An entry with nothing to carry (an event) is never an errand.
-- - A buff already on the player hides the turn-ins that give it (Songflower Serenade, Agamaggan's buffs).
-- - Never its own row, never a reason to leave or reorder the ring: it only reads the plan (RingPlan.Now).
local _, ns = ...
local E, W, D, V = ns.Forever, ns.WaysideNodes, ns.RepeatableData, ns.QuestValue
if not (E and W and D and W.Along) then return end

local floor, sqrt, format = math.floor, math.sqrt, string.format
local pairs, ipairs, type, sort, concat, unpack = pairs, ipairs, type, table.sort, table.concat, unpack
local setmetatable, rawget, rawset = setmetatable, rawget, rawset

local T = {}
ns.TurnInErrands = T
-- REACH: yards off the way to the Stop, as Wayside nodes. HUB_REACH: yards from the Hub's centre while the player is
-- in that Hub, the size of a Hub (RingPlan's HUB_YARDS), so a turn-in anywhere in camp counts and none outside it.
local REACH, HUB_REACH = 60, 120
-- The kinds this errand offers now; reputation and currency need Wanted rewards first (ticket 05).
local KINDS = {buff = true, experience = true}
local SIDE = {Alliance = 1, Horde = 2}
local CLASS_IDS = {WARRIOR = 1, PALADIN = 2, HUNTER = 3, ROGUE = 4, PRIEST = 5, SHAMAN = 7, MAGE = 8, WARLOCK = 9,
    DRUID = 11}

local function call(fn, ...)
    if type(fn) ~= 'function' then return nil end
    local r = {pcall(fn, ...)}
    if r[1] then return unpack(r, 2, 4) end
end
local function num(v) return type(v) == 'number' and v == v end
local function hasBit(mask, n) return floor(mask / 2 ^ (n - 1)) % 2 == 1 end

-- ---------------------------------------------------------------- the list, by map (built once, on first use)
local byMap
local function turnInsOn(mapID)
    if not byMap then
        byMap = {}
        for id, q in pairs(D.quests or {}) do
            for _, spot in ipairs(q.turnIn or {}) do
                if spot.map then
                    local list = byMap[spot.map] or {}
                    byMap[spot.map] = list
                    list[#list + 1] = {id = id, q = q, spot = spot}
                end
            end
        end
    end
    return byMap[mapID]
end

-- ---------------------------------------------------------------- what the character can hand in
-- Races are not checked: Forever opens classes to races the quest data never knew (Undead paladins, Dwarf shamans),
-- and faction plus class already pick out every class turn-in.
local function fits(q, s)
    if not (KINDS[q.kind] and q.items and q.items[1]) then return false end
    if q.side ~= 0 and q.side ~= SIDE[s.faction] then return false end
    if (q.minLevel or 1) > (s.level or 0) then return false end
    if q.classes then
        local id = CLASS_IDS[s.class]
        if not (id and hasBit(q.classes, id)) then return false end
    end
    if q.buff and s.buffs and s.buffs[q.buff] then return false end
    for _, it in ipairs(q.items) do
        local have = s.count and s.count(it[1])
        if not (num(have) and have >= it[2]) then return false end
    end
    return true
end

-- What the turn-in pays, in a few words: the buff, or the XP and money.
local function reward(q)
    if q.kind == 'buff' then return q.buff end
    local parts = {}
    if num(q.xp) and q.xp > 0 then parts[#parts + 1] = q.xp .. ' XP' end
    if num(q.money) and q.money > 0 and V then parts[#parts + 1] = V.Money(q.money) end
    return concat(parts, ' and ')
end

-- Where the turn-in lies from the player (yards east and south) when it is in reach: in the Hub the player stands in
-- (hub = that Hub's centre), or along the way to the Stop. Nil when out of reach.
local function offsetInReach(s, hub, to, spot, w, h)
    local pos = s.position
    if hub then
        local hx, hy = W.YardsTo(hub, spot.x, spot.y, w, h)
        if hx * hx + hy * hy <= HUB_REACH * HUB_REACH then return W.YardsTo(pos, spot.x, spot.y, w, h) end
    end
    if to and to.mapID == pos.mapID and num(to.x) and num(to.y) then return W.Along(pos, to, spot.x, spot.y, w, h, REACH) end
end

-- ---------------------------------------------------------------- the errand under the current step
-- s: the character (position {mapID, x, y} in map percent, faction, level, class, hub = the Hub's name while in one,
-- measured from the ring's Hub (RingPlan.Now's anchor),
-- buffs[name] = true, count(itemID) = how many are in the bags); step: the current step (id, destination); facing:
-- radians or nil. Returns {name, mapID, x, y, yards, side, rewards = {...}, more} for the nearest turn-in, or nil.
function T.Find(s, step, facing)
    local pos = type(s) == 'table' and s.position
    if type(pos) ~= 'table' or not (pos.mapID and num(pos.x) and num(pos.y)) or type(step) ~= 'table' then return end
    local ring = ns.RingPlan and call(ns.RingPlan.Now)
    if not (ring and ring.places and step.id ~= nil and ring.places[step.id]) then return end
    local list = turnInsOn(pos.mapID)
    if not list then return end
    local w, h = W.MapSize(pos.mapID)
    if not w then return end
    -- The Hub counts only while the player stands in it and it is the ring's Hub on this map.
    local anchor = ring.anchor
    local hub = s.hub and type(anchor) == 'table' and anchor.mapID == pos.mapID and num(anchor.x) and num(anchor.y)
        and anchor or nil
    local spots, found = {}, {}
    for _, entry in ipairs(list) do
        local spot = entry.spot
        if num(spot.x) and num(spot.y) and fits(entry.q, s) then
            local dx, dy = offsetInReach(s, hub, step.destination, spot, w, h)
            if dx then
                local key = format('%s:%.2f:%.2f', spot.name, spot.x, spot.y)
                local hit = spots[key]
                if not hit then
                    hit = {name = spot.name, mapID = pos.mapID, x = spot.x, y = spot.y, yards = sqrt(dx * dx + dy * dy),
                        side = W.Side(dx, dy, facing), ids = {}}
                    spots[key] = hit
                    found[#found + 1] = hit
                end
                hit.ids[#hit.ids + 1] = entry.id
            end
        end
    end
    if not found[1] then return end
    sort(found, function(a, b) return a.yards < b.yards end)
    local best = found[1]
    sort(best.ids)
    best.rewards = {}
    for i, id in ipairs(best.ids) do best.rewards[i] = reward(D.quests[id]) end
    best.more = #found - 1
    return best
end

-- The line under the current step: "Mangletooth, 15 yd ahead: Agamaggan's Strength (+4 more)".
function T.Text(hit)
    if not (hit and hit.rewards and hit.rewards[1]) then return nil end
    local text = W.Where(hit) .. ': ' .. hit.rewards[1]
    if #hit.rewards > 1 then text = text .. format(' (+%d more)', #hit.rewards - 1) end
    if (hit.more or 0) > 0 then text = text .. format('; %d more turn-in%s nearby', hit.more, hit.more > 1 and 's' or '') end
    return text
end

-- ---------------------------------------------------------------- the live character
-- The player's buffs by name, read on first lookup only (most steps have no buff turn-in in reach).
local function liveBuffs()
    return setmetatable({}, {__index = function(t, name)
        local seen = rawget(t, 0)
        if not seen then
            seen = {}
            rawset(t, 0, seen)
            local api = C_UnitAuras
            for i = 1, 80 do
                local aura
                if api and api.GetAuraDataByIndex then
                    local a = call(api.GetAuraDataByIndex, 'player', i, 'HELPFUL')
                    aura = type(a) == 'table' and a.name or nil
                else
                    aura = call(UnitBuff, 'player', i)
                end
                if type(aura) ~= 'string' then break end
                seen[aura] = true
            end
        end
        return seen[name]
    end})
end
local function liveCount(itemID) return call(GetItemCount, itemID) end

-- For the step list (Main.lua): the line for this step now, or nil. Remembers the step so the line keeps up as the
-- player moves; a nil step (no line wanted) stops that.
function T.Line(step)
    T.step = step
    T.hit, T.shown = nil, nil
    if not step then return nil end
    local s = E.state or call(E.Snapshot)
    local pos = call(E.CurrentPosition)
    if not (type(s) == 'table' and pos) or call(IsInInstance) then return nil end
    local R = ns.RingPlan
    T.hit = T.Find({position = pos, faction = s.faction, level = s.level, class = s.class,
        hub = R and call(R.HubAt, pos), buffs = liveBuffs(), count = liveCount}, step, call(GetPlayerFacing))
    T.shown = T.Text(T.hit)
    return T.shown
end

-- On the parchment step list, under the How and "On the way:" lines: "Turn in:" in GF's teal, the line in the step's
-- ink. `shownIn` is the text the line is drawn in: while it is off screen the line stops following the player.
function T.Display(step, shownIn)
    T.shownIn = shownIn
    local text = T.Line(step)
    return text and ('|cff057361Turn in:|r ' .. text) or nil
end

-- Every half second while the step list shows the line: follow the player, the bags and the buffs; when the words
-- change, the list redraws.
local ticker = CreateFrame and CreateFrame('Frame')
if ticker and ticker.SetScript then
    local age = 0
    ticker:SetScript('OnUpdate', function(_, delta)
        age = age + (delta or 0)
        if age < 0.5 then return end
        age = 0
        local onScreen = T.step and T.shownIn and call(T.shownIn.IsVisible, T.shownIn)
        if not onScreen then
            T.hit, T.shown = nil, nil
        else
            local before = T.shown
            if T.Line(T.step) ~= before then call(ns.UI and ns.UI.Refresh, true) end
        end
    end)
end
