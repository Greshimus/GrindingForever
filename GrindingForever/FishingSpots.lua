-- "Fish here" cards for the Farming tab: the nearest open-water Fishing spot on the player's continent, for a picked
-- fish or for skill-ups. Reads GrindingForeverFishingSpots (Data/FishingSpots.lua): per zone its waters, each with the
-- Fishing skill to catch anything there (catch_from), the skill from which nothing gets away (no_getaways_from), its
-- fish and shore spots. A water's skill rule is Classic's: a catch needs catch_from with pole, lure and other boosts,
-- and every bite counts toward a skill-up, even one that gets away, in any water.
-- With a fish picked: the nearest water where it bites at the player's skill, else (red) the nearest where it bites.
-- With none: the nearest water where the player catches and fish still get away, and "outgrown" when the nearest
-- water of all no longer lets any get away.
local _, ns = ...
local floor, format, concat, sort = math.floor, string.format, table.concat, table.sort
local pairs, ipairs, type = pairs, ipairs, type

local FS = {}
ns.FishingSpots = FS
local RED = "|cffc41e1e"

local function data()
    local d = GrindingForeverFishingSpots
    return type(d) == "table" and type(d.zones) == "table" and d or nil
end

local function read(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b, c = pcall(fn, ...)
    if ok then return a, b, c end
end

local function finite(v) return type(v) == "number" and v == v and v > -1e12 and v < 1e12 end

-- The player's world place (continent, x, y in yards), or nil off the map.
local function worldOf(position, world)
    if type(position) ~= "table" or position.status ~= "available" or type(position.mapID) ~= "number"
        or not finite(position.x) or not finite(position.y) then return nil end
    local continent, x, y = read(world, position.mapID, position.x * 100, position.y * 100)
    if continent and finite(x) and finite(y) then return { continent = continent, x = x, y = y } end
end

-- Every water on the player's continent with its nearest spot and the distance in yards, nearest first.
local function watersNear(here, world)
    local d, out = data(), {}
    for zoneID, zone in pairs(d.zones) do
        for _, place in ipairs(zone.places or {}) do
            local spots, best = place.spots or {}, nil
            for i = 1, #spots - 1, 2 do
                local continent, x, y = read(world, zoneID, spots[i], spots[i + 1])
                if continent == here.continent and finite(x) and finite(y) then
                    local yards = ((x - here.x) ^ 2 + (y - here.y) ^ 2) ^ 0.5
                    if not best or yards < best.yards then best = { yards = yards, x = spots[i], y = spots[i + 1] } end
                end
            end
            if best then
                out[#out + 1] = { zone_id = zoneID, zone = zone.name, place = place, yards = best.yards, x = best.x, y = best.y }
            end
        end
    end
    sort(out, function(a, b)
        if a.yards ~= b.yards then return a.yards < b.yards end
        if a.zone_id ~= b.zone_id then return a.zone_id < b.zone_id end
        return a.place.name < b.place.name
    end)
    return out
end

-- A fish's share of a water's catch and whether it bites only in a season, or nil when it doesn't bite there.
local function fishIn(place, item)
    local fish = place.fish or {}
    for i = 1, #fish - 2, 3 do
        if fish[i] == item then return fish[i + 1], fish[i + 2] == 1 end
    end
end

local function percent(chance)
    local p = chance * 100
    return p >= 1 and format("%d%%", floor(p + 0.5)) or format("%.1f%%", p)
end

local function nameOf(item)
    local d = data()
    return d and d.names and d.names[item] or ("Item " .. item)
end

local function bitesText(name, place)
    if place.catch_from <= 1 then return name .. " bites at any skill" end
    return name .. " bites from Fishing " .. place.catch_from
end

-- The three likeliest catches of a water.
local function fishList(place)
    local fish, names = place.fish or {}, {}
    for i = 1, #fish - 2, 3 do
        if #names < 3 then names[#names + 1] = nameOf(fish[i]) .. " " .. percent(fish[i + 1]) end
    end
    return "Fish: " .. concat(names, ", ")
end

local function cardFor(water, lines, red)
    local name = water.place.name == water.zone and water.zone or (water.place.name .. ", " .. water.zone)
    local title = "Fish here · " .. name
    local all = { format("%.1f, %.1f · %d yd away", water.x, water.y, floor(water.yards + 0.5)) }
    for _, line in ipairs(lines) do all[#all + 1] = line end
    if water.place.partial then all[#all + 1] = "Catch list incomplete here (Classic figures)." end
    return { title = red and (RED .. title .. "|r") or title, lines = all, red = red or false, zone_id = water.zone_id,
        zone = water.zone, place = water.place.name, x = water.x, y = water.y, yards = water.yards,
        catch_from = water.place.catch_from, no_getaways_from = water.place.no_getaways_from }
end

local function fishCard(item, skill, waters)
    local bites, any
    for _, water in ipairs(waters) do
        if fishIn(water.place, item) then
            any = any or water
            if skill and water.place.catch_from <= skill then bites = water; break end
        end
    end
    local water = bites or any
    if not water then return nil end
    local chance, seasonal = fishIn(water.place, item)
    local name = nameOf(item)
    local lines = { bitesText(name, water.place) .. "; nothing gets away from Fishing " .. water.place.no_getaways_from .. ".",
        name .. " " .. percent(chance) .. " of catches." }
    if not bites then
        lines[#lines + 1] = RED .. "Needs Fishing " .. water.place.catch_from .. " (you have " .. (skill or 0) .. ")|r"
    end
    if seasonal then lines[#lines + 1] = name .. " is seasonal, months unknown." end
    local card = cardFor(water, lines, not bites)
    card.item = item
    return card
end

local function skillUpCard(skill, waters)
    local nearest, target = waters[1], nil
    for _, water in ipairs(waters) do
        local p = water.place
        if p.catch_from <= skill and skill < p.no_getaways_from then target = water; break end
    end
    if not nearest then return nil end
    local lines = {}
    local outgrown = skill >= nearest.place.no_getaways_from and nearest ~= target
    if outgrown then
        lines[#lines + 1] = "Outgrown: nothing gets away at " .. nearest.place.name .. " from Fishing "
            .. nearest.place.no_getaways_from .. "." .. (target and " Next: this water." or "")
    end
    local water = target or nearest
    if target then
        lines[#lines + 1] = "You catch here; fish still get away until Fishing " .. water.place.no_getaways_from .. "."
    elseif skill < water.place.catch_from then
        lines[#lines + 1] = RED .. "Needs Fishing " .. water.place.catch_from .. " (you have " .. skill .. ")|r"
    else
        lines[#lines + 1] = "You've outgrown every water GF knows on this continent; every bite still counts toward a skill-up."
    end
    lines[#lines + 1] = fishList(water.place)
    return cardFor(water, lines, skill < water.place.catch_from)
end

-- The card for a picked fish (item) or, with item nil, for skill-ups; skill is Fishing with boosts. Nil when no water
-- serves it, when the player has no place on the world map, or (skill-ups) without Fishing.
function FS.Card(item, skill, position, world)
    if not data() then return nil end
    if item == nil and type(skill) ~= "number" then return nil end
    world = world or (ns.Retail and ns.Retail.Client and ns.Retail.Client.WorldPosition)
    local here = worldOf(position, world)
    if not here then return nil end
    local waters = watersNear(here, world)
    if item ~= nil then return fishCard(item, skill, waters) end
    return skillUpCard(skill, waters)
end

-- The card for a Farming tab selection (materials with .id): the first picked fish any water gives, else skill-ups.
function FS.ForSelection(selected, skill, position, world)
    for _, material in ipairs(type(selected) == "table" and selected or {}) do
        if type(material) == "table" and FS.Gives(material.id) then return FS.Card(material.id, skill, position, world) end
    end
    return FS.Card(nil, skill, position, world)
end

-- The player's Fishing with boosts (pole, lure, gear: the game's skill modifier), or nil without Fishing.
function FS.FishingSkill()
    local count = read(GetNumSkillLines) or 0
    for i = 1, count do
        local ok, name, header, _, rank, _, modifier = pcall(GetSkillLineInfo, i)
        if ok and not header and name == "Fishing" and type(rank) == "number" then
            return rank + (type(modifier) == "number" and modifier or 0)
        end
    end
    local planner = ns.FarmingPlanner
    local rank = planner and planner.Skill and read(planner.Skill, "Fishing")
    return type(rank) == "number" and rank or nil
end

-- Puts the game's own map pin on a card's spot and tracks it. True when the pin is set.
function FS.Pin(card)
    if type(card) ~= "table" or not (C_Map and C_Map.SetUserWaypoint and UiMapPoint) then return false end
    local point = read(UiMapPoint.CreateFromCoordinates, card.zone_id, card.x / 100, card.y / 100)
    if not point or read(C_Map.SetUserWaypoint, point) == false then return false end
    if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then read(C_SuperTrack.SetSuperTrackedUserWaypoint, true) end
    return true
end

-- Whether any water gives an item (the Farming tab shows a Fish here card only for those).
function FS.Gives(item)
    local d = data()
    if not d then return false end
    for _, zone in pairs(d.zones) do
        for _, place in ipairs(zone.places or {}) do
            if fishIn(place, item) then return true end
        end
    end
    return false
end

GrindingForeverFishingSpotLookup = FS
