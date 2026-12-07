-- Offline-compiled route packs with active-zone lazy decoding (the Farming tab's routes, built offline by GF).
local floor, min, byte = math.floor, math.min, string.byte
local match, gmatch, sub, find = string.match, string.gmatch, string.sub, string.find
local sort, concat = table.sort, table.concat
local Runtime = {}
local packedZones, active, activeID = {}, nil, nil
local profiles = { walk = "w", walking = "w", mount = "m", mounted = "m", aquatic = "a" }
local profileNames = { w = "walk", m = "mount", a = "aquatic" }
local digits = "0123456789abcdefghijklmnopqrstuvwxyz"
local MAX_PAYLOAD, MAX_RECORDS, MAX_POINTS = 64 * 1024 * 1024, 1000000, 20000
local SCALE = 1000000

local function decodeInteger(text)
    if type(text) ~= "string" or #text == 0 or #text > 11 then error("Invalid route integer") end
    local value = 0
    for i = 1, #text do
        local code = byte(text, i)
        local digit = code >= 48 and code <= 57 and code - 48 or code >= 97 and code <= 122 and code - 87
        if not digit or digit >= 36 then error("Invalid route digit") end
        value = value * 36 + digit
        if value > 9007199254740991 then error("Route integer overflow") end
    end
    return value
end

local function encodeInteger(value)
    local result = ""
    repeat
        local digit = value % 36
        result = sub(digits, digit + 1, digit + 1) .. result
        value = floor(value / 36)
    until value == 0
    return result
end

local function resourceKey(resources, profile)
    if type(resources) ~= "table" then return nil end
    local copy, seen = {}, {}
    for i = 1, #resources do
        local item = resources[i]
        if type(item) ~= "number" or item < 1 or item ~= floor(item) then return nil end
        if not seen[item] then copy[#copy + 1], seen[item] = item, true end
    end
    if #copy == 0 or #copy > 4 or not profiles[profile] then return nil end
    sort(copy)
    for i = 1, #copy do copy[i] = encodeInteger(copy[i]) end
    return concat(copy, ".") .. ":" .. profiles[profile], seen
end

local function openZone(mapID, payload)
    if #payload > MAX_PAYLOAD then error("Route pack too large") end
    local ending = find(payload, "|", 1, true)
    if not ending or ending > 100 then error("Invalid route header") end
    local routes, lookups, count, aliases = match(sub(payload, 1, ending - 1), "^GF2:([0-9a-z]+):([0-9a-z]+):([0-9a-z]+):([0-9a-z]+)$")
    if not routes then error("Invalid route pack version") end
    routes, lookups, count, aliases = decodeInteger(routes), decodeInteger(lookups), decodeInteger(count), decodeInteger(aliases)
    if routes < 1 or lookups < 1 or count > MAX_RECORDS or aliases > MAX_RECORDS or (count == 0 and aliases > 0) then error("Invalid route section sizes") end
    local routeStart, routeEnd = ending + 1, ending + routes
    local lookupStart, lookupEnd = routeEnd + 1, routeEnd + lookups
    if lookupEnd ~= #payload or sub(payload, routeStart, routeStart) ~= "|" or sub(payload, routeEnd, routeEnd) ~= "|"
        or sub(payload, lookupStart, lookupStart) ~= "|" or sub(payload, lookupEnd, lookupEnd) ~= "|" then error("Truncated route pack") end
    return { mapID = mapID, payload = payload, routeStart = routeStart, routeEnd = routeEnd,
        lookupStart = lookupStart, lookupEnd = lookupEnd, routeCount = count, routes = {}, routeMetrics = {} }
end

local function recordBounds(zone, needle, first, last)
    local start = find(zone.payload, needle, first, true)
    if not start or start > last then return nil end
    local duplicate = find(zone.payload, needle, start + 1, true)
    if duplicate and duplicate <= last then error("Duplicate route record") end
    local ending = find(zone.payload, "|", start + 1, true)
    if not ending or ending > last then error("Unterminated route record") end
    return start, ending
end

local function recordFor(zone, needle, first, last)
    local start, ending = recordBounds(zone, needle, first, last)
    if not start then return nil end
    return sub(zone.payload, start + 1, ending - 1)
end

local function decodePoints(text, expected)
    if expected < 4 or expected > MAX_POINTS then error("Invalid route point count") end
    local points, x, y = {}, 0, 0
    for pair in gmatch(text, "[^,]+") do
        local a, b = match(pair, "^([0-9a-z]+)%.([0-9a-z]+)$")
        if not a then error("Invalid route delta pair") end
        local dx, dy = decodeInteger(a), decodeInteger(b)
        x = x + (dx % 2 == 0 and dx / 2 or -(dx + 1) / 2)
        y = y + (dy % 2 == 0 and dy / 2 or -(dy + 1) / 2)
        if x < 0 or x > 100 * SCALE or y < 0 or y > 100 * SCALE then error("Route coordinate out of bounds") end
        points[#points + 1] = { x / SCALE, y / SCALE }
        if #points > expected then error("Extra route points") end
    end
    if #points ~= expected then error("Truncated route") end
    if points[1][1] ~= points[#points][1] or points[1][2] ~= points[#points][2] then error("Route is not closed") end
    return points
end

local function routeHeader(zone, id)
    if id < 1 or id > zone.routeCount then error("Invalid route target") end
    local first, last = recordBounds(zone, "|R" .. encodeInteger(id) .. ":", zone.routeStart, zone.routeEnd)
    if not first then error("Missing route geometry") end
    local header = sub(zone.payload, first + 1, min(last - 1, first + 96))
    local route, count, total, wet, swim, pointsStart = match(header, "^R([0-9a-z]+):([0-9a-z]+):([0-9a-z]+):([0-9a-z]+):([0-9a-z]+):()")
    if not route or decodeInteger(route) ~= id then error("Invalid route geometry record") end
    count = decodeInteger(count)
    if count < 4 or count > MAX_POINTS then error("Invalid route point count") end
    total, wet, swim = decodeInteger(total) / SCALE, decodeInteger(wet) / SCALE, decodeInteger(swim) / SCALE
    if total <= 0 or wet > 100 or swim > total + 0.000001 then error("Invalid route metrics") end
    pointsStart = first + pointsStart
    if pointsStart >= last then error("Missing route coordinates") end
    local metrics = { total_units = total, water_pct = wet, max_swim_units = swim }
    return metrics, count, pointsStart, last - 1
end

local function requestedRoute(zone, id)
    if zone.routes[id] then return zone.routes[id], zone.routeMetrics[id] end
    local metrics, count, first, last = routeHeader(zone, id)
    local points = decodePoints(sub(zone.payload, first, last), count)
    zone.routes, zone.routeMetrics = { [id] = points }, { [id] = metrics }
    return points, metrics
end

local function poolMetadata(text, requested)
    if text == "" then return nil end
    local stops = {}
    for pair in gmatch(text, "[^,]+") do
        local item, distance = match(pair, "^([0-9a-z]+)%.([0-9a-z]+)$")
        if not item then error("Invalid provisional pool stop") end
        item, distance = decodeInteger(item), decodeInteger(distance) / SCALE
        if not requested[item] then error("Pool metadata belongs to an unrequested item") end
        stops[#stops + 1] = { item_id = item, pool_distance_native = distance, casting_verified = false }
    end
    return stops
end

local function selectionRecord(zone, resources, profile)
    local key, requested = resourceKey(resources, profile)
    if not key then return nil, "Invalid resource selection" end
    local record = recordFor(zone, "|L" .. key .. ":", zone.lookupStart, zone.lookupEnd)
    if not record then return nil, "No compiled route for this selection" end
    local items, mode, id, flags, pools = match(record, "^L([0-9a-z%.]+):([wma]):([0-9a-z]+):([0-9a-z]+):([0-9a-z%.,]*)$")
    if not items or items .. ":" .. mode ~= key then error("Invalid route alias") end
    id, flags = decodeInteger(id), decodeInteger(flags)
    if flags > 63 then error("Invalid route flags") end
    return id, flags, pools, mode, requested
end

local function selectionMetadata(zone, id, flags, pools, mode, requested, metric)
    local dismount = floor(flags / 2) % 2 == 1
    if dismount ~= (mode == "m" and metric.water_pct > 0) then error("Route water/profile flags disagree") end
    pools = poolMetadata(pools, requested)
    if pools and flags % 2 ~= 1 then error("A pool stop cannot claim verified casting") end
    return { mapID = zone.mapID, routeID = id, route_id = id, profile = profileNames[mode],
        total_units = metric.total_units, water_pct = metric.water_pct, max_swim_units = metric.max_swim_units,
        has_provisional_stops = flags % 2 == 1, requires_dismount = dismount,
        offline_candidate = floor(flags / 32) % 2 == 1,
        has_source_references = floor(flags / 16) % 2 == 1,
        season_dependent = floor(flags / 4) % 2 == 1,
        route_kind = floor(flags / 8) % 2 == 1 and "compact_farm" or "broad_circuit", pool_approaches = pools }
end

local function resolveRoute(zone, resources, profile)
    local id, flags, pools, mode, requested = selectionRecord(zone, resources, profile)
    if not id then return nil, flags end
    local points, metric = requestedRoute(zone, id)
    return points, selectionMetadata(zone, id, flags, pools, mode, requested, metric)
end

local function inspectSelection(mapID, resources, profile)
    local payload = packedZones[mapID]
    if not payload then return nil, "No route pack for this zone" end
    local zone = activeID == mapID and active or openZone(mapID, payload)
    local id, flags, pools, mode, requested = selectionRecord(zone, resources, profile)
    if not id then return nil, flags end
    local metric = routeHeader(zone, id)
    return selectionMetadata(zone, id, flags, pools, mode, requested, metric)
end

function Runtime.RegisterPackedZone(mapID, payload)
    if type(mapID) ~= "number" or mapID < 1 or mapID ~= floor(mapID) or type(payload) ~= "string" then return false end
    if packedZones[mapID] and packedZones[mapID] ~= payload then return false end
    packedZones[mapID] = payload
    return true
end

function Runtime.GetRegisteredZoneIDs()
    local ids = {}
    for mapID in pairs(packedZones) do ids[#ids + 1] = mapID end
    sort(ids)
    return ids
end

function Runtime.InspectSelection(mapID, resources, profile)
    local ok, metadata, reason = pcall(inspectSelection, mapID, resources, profile)
    if not ok then return nil, metadata end
    return metadata, reason
end

function Runtime.ActivateZone(mapID)
    if activeID == mapID then return active end
    local payload = packedZones[mapID]
    if not payload then return nil, "No route pack for this zone" end
    local ok, zone = pcall(openZone, mapID, payload)
    if not ok then return nil, zone end
    active, activeID = zone, mapID
    return active
end

function Runtime.ClearActiveZone() active, activeID = nil, nil end
function Runtime.GetActiveZoneID() return activeID end
function Runtime.GetRoute(resources, profile)
    if not active then return nil, "No active zone" end
    local ok, points, metadata = pcall(resolveRoute, active, resources, profile)
    if not ok then return nil, points end
    return points, metadata
end

function Runtime.Resolve(mapID, resources, profile)
    local zone, reason = Runtime.ActivateZone(mapID)
    if not zone then return nil, reason end
    return Runtime.GetRoute(resources, profile)
end

-- A route by its number in the zone pack: the Farming tab's cards name the route itself (farm routes ticket 08), so a
-- card that is not its zone's best for the picks still opens its own loop.
function Runtime.ResolveRoute(mapID, routeID)
    local zone, reason = Runtime.ActivateZone(mapID)
    if not zone then return nil, reason end
    if type(routeID) ~= "number" or routeID ~= floor(routeID) then return nil, "Invalid route target" end
    local ok, points, metric = pcall(requestedRoute, zone, routeID)
    if not ok then return nil, points end
    return points, { mapID = mapID, routeID = routeID, route_id = routeID, profile = "walk",
        total_units = metric.total_units, water_pct = metric.water_pct, max_swim_units = metric.max_swim_units }
end

GrindingForeverRouteRuntime = Runtime
return Runtime
