-- Farm route cards for the Farming tab: the routes for a selection of up to 4 items, ranked by the picks' combined
-- items per hour, the same for every character. Reads GrindingForeverFarmCards (Data/FarmRouteCards.lua), one packed
-- line per route: as plain tables the 13,000-odd cards would take about 77 MB, so they stay text and a line is decoded
-- only when it passes every pick. A pick needs as many of its own spawns on the loop as a one-item route (min_spawns),
-- each pick of a mix pick_spawns; an item the route only passes costs its extra seconds a lap; a lap shorter than the
-- respawn waits for it. A School circuit (kind "school", ticket 09) counts schools, not spawns: it needs SCHOOL_SPAWNS
-- of them (school_circuits.py's MIN_SCHOOLS).
local _, ns = ...
local max, min, floor, sort, concat = math.max, math.min, math.floor, table.sort, table.concat
local find, match, gmatch, sub = string.find, string.match, string.gmatch, string.sub
local pairs, ipairs, tonumber, type = pairs, ipairs, tonumber, type

local Lookup = {}
ns.FarmRoutes = Lookup
Lookup.NO_LOOP, Lookup.NO_ROUTE, Lookup.BAD =
    "No known loop for this mix of items.", "No known loop for this item.", "Pick 1 to 4 items."
Lookup.SCHOOL_SPAWNS = 3

local function data()
    local farm = GrindingForeverFarmCards
    return type(farm) == "table" and type(farm.cards) == "table" and farm or nil
end

-- A selection checked once: the picks (each once), which items are picks, and the spawns each pick needs.
local function selectionOf(selection)
    local farm = data()
    if not farm then return nil, Lookup.NO_ROUTE end
    if type(selection) ~= "table" or #selection < 1 or #selection > farm.max_picks then return nil, Lookup.BAD end
    local picks, picked = {}, {}
    for i = 1, #selection do
        local item = selection[i]
        if type(item) ~= "number" or item < 1 or item ~= floor(item) then return nil, Lookup.BAD end
        if not picked[item] then picked[item] = true; picks[#picks + 1] = item end
    end
    return { farm = farm, picks = picks, picked = picked, need = #picks == 1 and farm.min_spawns or farm.pick_spawns }
end

-- A zone's trip names (farm-routes 19: a Gathering trip names its route by place and mobs, not by items), split once.
local tripNames = {}
local function tripName(zone, n)
    local list = tripNames[zone]
    if not list then
        list = {}
        local farm = data()
        for name in gmatch(farm and type(farm.trips) == "table" and farm.trips[zone] or "", "[^\n]+") do
            list[#list + 1] = name
        end
        tripNames[zone] = list
    end
    return list[n]
end

-- "route;kind;min;max;lap;respawn;cycle;yards;name;item:a lap:spawns:extra,...;unconfirmed,...;place;trip" -> the
-- route. Routes of one zone with the same place number are in the same place (the subzone they are named after).
-- trip: the route's line in the zone's trip names; trip_name falls back to the route's own name.
local function decode(zone, line)
    local id, kind, low, high, lap, respawn, cycle, yards, name, yields, unconfirmed, place, trip =
        match(line, "^(%d+);([%w_]+);(%d+);(%d+);(%d+);(%d+);(%d+);(%d+);([^;]+);([^;]*);([%d,]*);(%d+);(%d+)$")
    if not id then return nil end
    local route = { zone_id = zone, route_id = tonumber(id), kind = kind, min_level = tonumber(low),
        max_level = tonumber(high), lap_seconds = tonumber(lap), respawn_seconds = tonumber(respawn),
        cycle_seconds = tonumber(cycle), yards = tonumber(yards), name = name, place = tonumber(place), yields = {},
        unconfirmed = {}, trip_name = tripName(zone, tonumber(trip)) or name }
    for item, amount, spawns, extra in gmatch(yields, "(%d+):([%d%.eE%+%-]+):(%d+):(%d+)") do
        route.yields[tonumber(item)] = { tonumber(amount), tonumber(spawns), tonumber(extra) }
    end
    for item in gmatch(unconfirmed, "%d+") do route.unconfirmed[tonumber(item)] = true end
    return route
end

-- Gathering trips (GatheringTrips.lua) read every route of a kind.
Lookup.Decode = decode

local function passesAll(line, picks)
    local yields = "," .. (match(line, ";([^;]*);[%d,]*;%d+;%d+$") or "") .. ","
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

-- A card to rank: what ordering needs. Lookup.Fill adds what a shown card says.
local function rankable(route, sel)
    local need = route.kind == "school" and min(sel.need, Lookup.SCHOOL_SPAWNS) or sel.need
    local amount, cycle = lapFor(route, sel.picks, need)
    if not amount then return nil end
    return { zone_id = route.zone_id, route_id = route.route_id, name = route.name, place = route.place, kind = route.kind,
        min_level = route.min_level, max_level = route.max_level, lap_seconds = route.lap_seconds,
        cycle_seconds = cycle, yards = route.yards, picks = sel.picks,
        rate = amount * 3600 / cycle, items_per_hour = round1(amount * 3600 / cycle), route = route }
end

-- Each pick's items per hour, the "also" drops, and which of the shown items lean on an unconfirmed drop chance.
function Lookup.Fill(card, selection)
    local route = card.route
    if not route then return card end
    local sel = selectionOf(selection)
    if not sel then return card end
    local farm, each, unsure = sel.farm, {}, {}
    for i, item in ipairs(sel.picks) do
        each[i] = { item_id = item, name = farm.names[item],
            items_per_hour = round1(route.yields[item][1] * 3600 / card.cycle_seconds) }
        if route.unconfirmed[item] then unsure[#unsure + 1] = farm.names[item] or ("Item " .. item) end
    end
    card.items = each
    card.also, card.also_text = alsoDrops(farm, route, sel.picked)
    for _, drop in ipairs(card.also) do
        if route.unconfirmed[drop.item_id] then unsure[#unsure + 1] = drop.name or ("Item " .. drop.item_id) end
    end
    card.unconfirmed_text = #unsure > 0 and ("unconfirmed chance: " .. concat(unsure, ", ")) or nil
    card.route = nil
    return card
end

-- The zones with a route that passes every pick, in map order.
function Lookup.Zones(selection)
    local sel = selectionOf(selection)
    if not sel then return {} end
    local count, zones = {}, {}
    for _, item in ipairs(sel.picks) do
        for zone in gmatch(sel.farm.zones[item] or "", "%d+") do
            zone = tonumber(zone)
            count[zone] = (count[zone] or 0) + 1
            if count[zone] == #sel.picks then zones[#zones + 1] = zone end
        end
    end
    sort(zones)
    return zones
end

-- One zone's cards for a selection, unranked and not yet filled (the Farming tab looks one zone a frame).
function Lookup.ZoneCards(selection, zone)
    local sel = selectionOf(selection)
    local cards = {}
    local text = sel and sel.farm.cards[zone]
    if not text then return cards end
    for line in gmatch(text, "[^\n]+") do
        if passesAll(line, sel.picks) then
            local route = decode(zone, line)
            local card = route and rankable(route, sel)
            if card then cards[#cards + 1] = card end
        end
    end
    return cards
end

-- One route's filled card for a selection, or nil when that route no longer serves it.
function Lookup.Card(selection, zone, routeID)
    local sel = selectionOf(selection)
    local text = sel and sel.farm.cards[zone]
    if not (text and type(routeID) == "number") then return nil end
    local head = routeID .. ";"
    local start = sub(text, 1, #head) == head and 1 or find(text, "\n" .. head, 1, true)
    if not start then return nil end
    if start > 1 then start = start + 1 end
    local route = decode(zone, sub(text, start, (find(text, "\n", start, true) or #text + 1) - 1))
    local card = route and rankable(route, sel)
    return card and Lookup.Fill(card, selection) or nil
end

-- Best first: items per hour, then map and route number (the Farming tab breaks ties on the shown figure by distance).
function Lookup.ByRate(a, b)
    if a.rate ~= b.rate then return a.rate > b.rate end
    if a.zone_id ~= b.zone_id then return a.zone_id < b.zone_id end
    return a.route_id < b.route_id
end

-- Every card for a selection, best first and filled, or an empty list and the "no known loop" message.
function Lookup.Cards(selection)
    local sel, why = selectionOf(selection)
    if not sel then return {}, why end
    local cards = {}
    for _, zone in ipairs(Lookup.Zones(selection)) do
        for _, c in ipairs(Lookup.ZoneCards(selection, zone)) do cards[#cards + 1] = c end
    end
    if #cards == 0 then return cards, #sel.picks == 1 and Lookup.NO_ROUTE or Lookup.NO_LOOP end
    sort(cards, Lookup.ByRate)
    for _, c in ipairs(cards) do Lookup.Fill(c, selection) end
    return cards
end

GrindingForeverFarmLookup = Lookup
