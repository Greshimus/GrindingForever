-- Farm route cards for the Farming tab: the routes for a selection of up to 4 items, ranked by the picks' combined
-- items per hour, the same for every character. Reads GrindingForeverFarmCards (Data/FarmRouteCards.lua): one packed
-- line per route, decoded only when it passes every pick, so the 16,000-odd cards stay a few MB of text in memory.
-- A pick needs as many of its own spawns on the loop as a one-item route (min_spawns), each pick of a mix pick_spawns;
-- an item the route only passes adds its extra seconds a lap; a lap shorter than the respawn waits for it.
local _, ns = ...
local max, min, floor, sort, concat = math.max, math.min, math.floor, table.sort, table.concat
local find, match, gmatch, sub, tonumber, type = string.find, string.match, string.gmatch, string.sub, tonumber, type

local Lookup = {}
ns.FarmRoutes = Lookup
Lookup.NO_LOOP, Lookup.NO_ROUTE, Lookup.BAD =
    "No known loop for this mix of items.", "No known loop for this item.", "Pick 1 to 4 items."

local function data()
    local farm = GrindingForeverFarmCards
    return type(farm) == "table" and type(farm.cards) == "table" and farm or nil
end

local function validPicks(selection, limit)
    if type(selection) ~= "table" or #selection < 1 or #selection > limit then return nil end
    local picks, seen = {}, {}
    for i = 1, #selection do
        local item = selection[i]
        if type(item) ~= "number" or item < 1 or item ~= floor(item) then return nil end
        if not seen[item] then seen[item] = true; picks[#picks + 1] = item end
    end
    return picks, seen
end

-- "route;kind;min;max;lap;respawn;cycle;yards;name;item:a lap:spawns:extra,..." -> the route.
local function decode(zone, line)
    local id, kind, low, high, lap, respawn, cycle, yards, name, yields =
        match(line, "^(%d+);([%w_]+);(%d+);(%d+);(%d+);(%d+);(%d+);(%d+);([^;]+);(.*)$")
    if not id then return nil end
    local route = { zone_id = zone, route_id = tonumber(id), kind = kind, min_level = tonumber(low),
        max_level = tonumber(high), lap_seconds = tonumber(lap), respawn_seconds = tonumber(respawn),
        cycle_seconds = tonumber(cycle), yards = tonumber(yards), name = name, yields = {} }
    for item, amount, spawns, extra in gmatch(yields, "(%d+):([%d%.e%-]+):(%d+):(%d+)") do
        route.yields[tonumber(item)] = { tonumber(amount), tonumber(spawns), tonumber(extra) }
    end
    return route
end

local function passesAll(line, picks)
    local yields = "," .. (match(line, ";([^;]*)$") or "") .. ","
    for i = 1, #picks do
        if not find(yields, "," .. picks[i] .. ":", 1, true) then return false end
    end
    return true
end

-- Items a lap and the lap with stops for the picks it only passes, or nil when it passes fewer than `need` of one.
local function lapFor(route, picks, need)
    local amount, extra = 0, 0
    for i = 1, #picks do
        local y = route.yields[picks[i]]
        if not y or y[2] < need then return nil end
        amount, extra = amount + y[1], extra + y[3]
    end
    return amount, max(route.lap_seconds + extra, route.respawn_seconds)
end

local function round1(v) return floor(v * 10 + 0.5) / 10 end

-- The other items a route gives from enough spawns, most per hour first.
local function alsoDrops(farm, route, picked)
    local rest = {}
    for item, y in pairs(route.yields) do
        if not picked[item] and y[2] >= farm.pick_spawns then
            local amount, cycle = lapFor(route, { item }, farm.pick_spawns)
            rest[#rest + 1] = { item_id = item, name = farm.names[item], rate = amount * 3600 / cycle }
        end
    end
    sort(rest, function(a, b) if a.rate ~= b.rate then return a.rate > b.rate end return a.item_id < b.item_id end)
    local shown, names = {}, {}
    for i = 1, min(#rest, farm.also_shown) do
        local drop = rest[i]
        shown[i] = { item_id = drop.item_id, name = drop.name, items_per_hour = round1(drop.rate) }
        names[i] = drop.name or ("Item " .. drop.item_id)
    end
    return shown, #names > 0 and ("also: " .. concat(names, ", ")) or nil
end

local function card(farm, route, picks, picked, need)
    local amount, cycle = lapFor(route, picks, need)
    local each = {}
    for i = 1, #picks do
        each[i] = { item_id = picks[i], name = farm.names[picks[i]],
            items_per_hour = round1(route.yields[picks[i]][1] * 3600 / cycle) }
    end
    local also, alsoText = alsoDrops(farm, route, picked)
    return { zone_id = route.zone_id, route_id = route.route_id, name = route.name, kind = route.kind,
        min_level = route.min_level, max_level = route.max_level, lap_seconds = route.lap_seconds,
        cycle_seconds = cycle, yards = route.yards, picks = picks,
        rate = amount * 3600 / cycle, items_per_hour = round1(amount * 3600 / cycle), items = each,
        also = also, also_text = alsoText }
end

local function prepare(selection)
    local farm = data()
    if not farm then return nil, Lookup.NO_ROUTE end
    local picks, picked = validPicks(selection, farm.max_picks)
    if not picks then return nil, Lookup.BAD end
    return farm, picks, picked, #picks == 1 and farm.min_spawns or farm.pick_spawns
end

-- The zones with a route that passes every pick, in map order.
function Lookup.Zones(selection)
    local farm, picks = prepare(selection)
    if not farm then return {} end
    local count, zones = {}, {}
    for i = 1, #picks do
        for zone in gmatch(farm.zones[picks[i]] or "", "%d+") do
            zone = tonumber(zone)
            count[zone] = (count[zone] or 0) + 1
            if count[zone] == #picks then zones[#zones + 1] = zone end
        end
    end
    sort(zones)
    return zones
end

-- One zone's cards for a selection, unranked (the Farming tab looks one zone a frame).
function Lookup.ZoneCards(selection, zone)
    local farm, picks, picked, need = prepare(selection)
    local cards = {}
    local text = farm and farm.cards[zone]
    if not text then return cards end
    for line in gmatch(text, "[^\n]+") do
        if passesAll(line, picks) then
            local route = decode(zone, line)
            if route and lapFor(route, picks, need) then cards[#cards + 1] = card(farm, route, picks, picked, need) end
        end
    end
    return cards
end

-- One route's card for a selection, or nil when that route no longer serves it.
function Lookup.Card(selection, zone, routeID)
    local farm, picks, picked, need = prepare(selection)
    local text = farm and farm.cards[zone]
    if not (text and type(routeID) == "number") then return nil end
    local head = routeID .. ";"
    local start = sub(text, 1, #head) == head and 1 or find(text, "\n" .. head, 1, true)
    if not start then return nil end
    if start > 1 then start = start + 1 end
    local line = sub(text, start, (find(text, "\n", start, true) or #text + 1) - 1)
    local route = decode(zone, line)
    return route and lapFor(route, picks, need) and card(farm, route, picks, picked, need) or nil
end

-- Best first: items per hour, then map and route number (the Farming tab breaks ties on the shown figure by distance).
function Lookup.ByRate(a, b)
    if a.rate ~= b.rate then return a.rate > b.rate end
    if a.zone_id ~= b.zone_id then return a.zone_id < b.zone_id end
    return a.route_id < b.route_id
end

-- Every card for a selection, best first, or an empty list and the "no known loop" message.
function Lookup.Cards(selection)
    local farm, picks = prepare(selection)
    if not farm then return {}, picks end
    local cards = {}
    for _, zone in ipairs(Lookup.Zones(selection)) do
        for _, c in ipairs(Lookup.ZoneCards(selection, zone)) do cards[#cards + 1] = c end
    end
    if #cards == 0 then return cards, #picks == 1 and Lookup.NO_ROUTE or Lookup.NO_LOOP end
    sort(cards, Lookup.ByRate)
    return cards
end

GrindingForeverFarmLookup = Lookup
