-- "Fish here" cards for the Farming tab: the nearest open-water Fishing spot on the player's continent, for a picked
-- fish or for skill-ups. Reads GrindingForeverFishingSpots (Data/FishingSpots.lua): per zone its waters, each with the
-- Fishing skill to catch anything there (catch_from), the skill from which nothing gets away (no_getaways_from), its
-- fish and shore spots. A water's skill rule is Classic's: a catch needs catch_from with pole, lure and other boosts,
-- and every bite counts toward a skill-up, even one that gets away, in any water. Where Forever players contradict it
-- (getaways_unconfirmed, farm routes ticket 24), only few fish get away from no_getaways_from, and the text says so.
-- With a fish picked: the nearest water where it bites at the player's skill, else (red) the nearest where it bites,
-- else the easiest water on the other continent. Distances are straight lines in world yards.
-- With none (farm routes ticket 22): skill-ups come from catches only, in any water, so the nearest water where nothing
-- gets away (green: every cast counts, or nearly where unconfirmed) with the nearest where some still do (yellow: better
-- fish) as a second line.
-- A card names its water as a destination and never says "here": the player is usually somewhere else (farm routes
-- ticket 21).
local _, ns = ...
local floor, format, concat, sort, tinsert = math.floor, string.format, table.concat, table.sort, table.insert
local pairs, ipairs, type, tostring = pairs, ipairs, type, tostring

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
FS.Finite = finite

-- The game's world position of a map point (continent, x, y in yards), as GF's Forever layer gives it.
function FS.DefaultWorld() return ns.Retail and ns.Retail.Client and ns.Retail.Client.WorldPosition end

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

-- A water's name with its zone: "Southfury River, Durotar", or just "Durotar" when the water is named for its zone.
local function placeName(place, zone)
    return place.name == zone and zone or (place.name .. ", " .. zone)
end

-- The skill from which a water stops losing fish, in words: "nothing gets away from Fishing 300".
local function getawayText(place)
    if place.getaways_unconfirmed then
        return "few get away from about Fishing " .. place.no_getaways_from .. " (unconfirmed)"
    end
    return "nothing gets away from Fishing " .. place.no_getaways_from
end
FS.GetawayText = getawayText

-- The same for a water that still loses fish at the player's skill.
local function stillLosesText(place)
    if place.getaways_unconfirmed then
        return "some still get away, few from about Fishing " .. place.no_getaways_from .. " (unconfirmed)"
    end
    return "some still get away until Fishing " .. place.no_getaways_from
end

local PARTIAL = "Catch list incomplete (Classic figures)."

local function cardFor(water, lines, red, heading)
    local title = heading .. " · " .. placeName(water.place, water.zone)
    local all = { format("%.1f, %.1f · %d yd away", water.x, water.y, floor(water.yards + 0.5)) }
    for _, line in ipairs(lines) do all[#all + 1] = line end
    if water.place.partial then all[#all + 1] = PARTIAL end
    return { title = red and (RED .. title .. "|r") or title, lines = all, red = red or false, zone_id = water.zone_id,
        zone = water.zone, place = water.place.name, x = water.x, y = water.y, yards = water.yards,
        catch_from = water.place.catch_from, no_getaways_from = water.place.no_getaways_from }
end

local function needsLine(place, skill)
    return RED .. "Needs Fishing " .. place.catch_from .. " (you have " .. (skill or 0) .. ")|r"
end

-- What a fish card says about the fish in a water: where it bites, its share, the skill it needs, its season.
local function fishLines(item, skill, place)
    local chance, seasonal = fishIn(place, item)
    local name = nameOf(item)
    local lines = { bitesText(name, place) .. "; " .. getawayText(place) .. ".",
        name .. " " .. percent(chance) .. " of catches." }
    if not (skill and place.catch_from <= skill) then lines[#lines + 1] = needsLine(place, skill) end
    if seasonal then lines[#lines + 1] = name .. " is seasonal, months unknown." end
    return lines
end

-- A fish no water on the player's continent gives: the easiest water on the other, without distance.
local function elsewhereCard(item, skill)
    local best
    for zoneID, zone in pairs(data().zones) do
        for _, place in ipairs(zone.places or {}) do
            if fishIn(place, item) and (not best or place.catch_from < best.place.catch_from
                or place.catch_from == best.place.catch_from and zoneID < best.zone_id) then
                best = { zone_id = zoneID, zone = zone.name, place = place }
            end
        end
    end
    if not best then return nil end
    local red = not (skill and best.place.catch_from <= skill)
    local lines = fishLines(item, skill, best.place)
    tinsert(lines, 1, "On the other continent.")
    if best.place.partial then lines[#lines + 1] = PARTIAL end
    local title = "Fish for " .. nameOf(item) .. " · " .. placeName(best.place, best.zone)
    return { title = red and (RED .. title .. "|r") or title, lines = lines, red = red, zone_id = best.zone_id,
        zone = best.zone, place = best.place.name, catch_from = best.place.catch_from,
        no_getaways_from = best.place.no_getaways_from, item = item, elsewhere = true }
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
    if not water then return elsewhereCard(item, skill) end
    local card = cardFor(water, fishLines(item, skill, water.place), not bites, "Fish for " .. nameOf(item))
    card.item = item
    return card
end

-- How a water fishes at the player's skill (farm routes ticket 22): "green" nothing gets away, so every cast counts
-- toward a skill-up (nearly every cast where getaways_unconfirmed); "yellow" some fish get away (only catches count:
-- slower skill-ups, better fish); "red" too hard to catch anything. Nil without a skill.
local function colourOf(place, skill)
    if type(skill) ~= "number" then return nil end
    if skill < place.catch_from then return "red" end
    return skill >= place.no_getaways_from and "green" or "yellow"
end
FS.Colour = colourOf

-- Fishing skill-ups come from catches only, in any water, up to the 300 cap (Method's Forever fishing guide, read
-- 2026-12-14). So the fastest skill-ups are in the nearest green water, and the nearest yellow water is named for
-- better fish. At the cap (rank 300, without boosts) there are no skill-ups left: the card names better fish.
local CAP = 300
local function skillUpCard(skill, waters, rank)
    local green, yellow, red
    for _, water in ipairs(waters) do
        local colour = colourOf(water.place, skill)
        if colour == "green" then green = green or water elseif colour == "yellow" then yellow = yellow or water
        else red = red or water end
        if green and yellow and red then break end
    end
    local nearest = waters[1]
    if not nearest then return nil end
    local lines = {}
    if type(rank) == "number" and rank >= CAP then
        local water = yellow or green or nearest
        lines[1] = "Fishing is at the top (" .. CAP .. "): no more skill-ups."
        if water == yellow then
            lines[2] = "Better fish there: " .. stillLosesText(water.place) .. "."
        elseif water == green then
            lines[2] = water.place.getaways_unconfirmed and "Few fish get away there (unconfirmed)."
                or "Every cast catches fish there."
            if red then
                lines[3] = "Better fish: " .. placeName(red.place, red.zone) .. ", from Fishing " .. red.place.catch_from
                    .. " (lures and gear count), " .. floor(red.yards + 0.5) .. " yd."
            end
        else
            lines[2] = needsLine(water.place, skill)
        end
        lines[#lines + 1] = fishList(water.place)
        return cardFor(water, lines, water ~= yellow and water ~= green, water == yellow and "Better fish" or "Fishing")
    end
    local water = green or yellow or nearest
    if water == green then
        lines[1] = water.place.getaways_unconfirmed
            and "Few fish get away there (unconfirmed), so nearly every cast counts toward a skill-up."
            or "Every cast catches fish there, so every catch counts toward a skill-up."
        if yellow then
            lines[2] = "Better fish, slower skill-ups: " .. placeName(yellow.place, yellow.zone) .. ", "
                .. floor(yellow.yards + 0.5) .. " yd."
        end
    elseif water == yellow then
        lines[1] = "Your Fishing catches fish there; " .. stillLosesText(water.place)
            .. ", and only catches count toward a skill-up."
    else
        lines[1] = needsLine(water.place, skill)
    end
    lines[#lines + 1] = fishList(water.place)
    return cardFor(water, lines, water ~= green and water ~= yellow, "Fishing skill-ups")
end

-- The card for a picked fish (item) or, with item nil, for skill-ups; skill is Fishing with boosts, rank without them
-- (read from the game when not given: at rank 300 the skill-up card names better fish). Nil when no water serves it,
-- when the player has no place on the world map, or (skill-ups) without Fishing.
-- The Farming tab lays out often: the last few answers are kept for the same place (to 1/200 of the map), skill,
-- item and world function.
local cache, cached = {}, 0
function FS.Card(item, skill, position, world, rank)
    if not data() then return nil end
    if item == nil and type(skill) ~= "number" then return nil end
    world = world or FS.DefaultWorld()
    local here = worldOf(position, world)
    if not here then return nil end
    if item == nil and rank == nil then rank = select(2, FS.FishingSkill()) end
    local key = concat({ position.mapID, floor(position.x * 200), floor(position.y * 200), tostring(skill),
        tostring(item), tostring(world), tostring(rank) }, ":")
    if cache[key] ~= nil then return cache[key] or nil end
    local waters = watersNear(here, world)
    local card
    if item ~= nil then card = fishCard(item, skill, waters) else card = skillUpCard(skill, waters, rank) end
    if cached >= 32 then cache, cached = {}, 0 end
    cache[key], cached = card or false, cached + 1
    return card
end

-- The routes page's card for a selection (materials with .id): the first picked fish any water gives, or nil.
function FS.ForPicks(selected, skill, position, world)
    for _, material in ipairs(type(selected) == "table" and selected or {}) do
        if type(material) == "table" and FS.Gives(material.id) then return FS.Card(material.id, skill, position, world) end
    end
end

-- The player's Fishing with boosts (pole, lure, gear: the game's skill modifier) and without them (the rank), or nil
-- without Fishing.
function FS.FishingSkill()
    local count = read(GetNumSkillLines) or 0
    for i = 1, count do
        local ok, name, header, _, rank, _, modifier = pcall(GetSkillLineInfo, i)
        if ok and not header and name == "Fishing" and type(rank) == "number" then
            return rank + (type(modifier) == "number" and modifier or 0), rank
        end
    end
    local planner = ns.FarmingPlanner
    local rank = planner and planner.Skill and read(planner.Skill, "Fishing")
    if type(rank) == "number" then return rank, rank end
    return nil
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

-- ---------------------------------------------------------------- for the Stat fish card (farm routes ticket 23)

-- The nearest water on the player's continent where a fish bites at the player's Fishing skill (with boosts):
-- {zone_id, zone, place, yards, seasonal}; else the easiest such water on the other continent, with elsewhere = true and
-- no yards. Nil when it bites nowhere at that skill, or the player has no place on the world map.
-- The card asks for several fish at once: the last place's water list is kept (same place to 1/200 of the map).
local near = {}
function FS.NearestBite(item, skill, position, world)
    if not data() or type(skill) ~= "number" then return nil end
    world = world or FS.DefaultWorld()
    local here = worldOf(position, world)
    if not here then return nil end
    local key = concat({ position.mapID, floor(position.x * 200), floor(position.y * 200), tostring(world) }, ":")
    if near.key ~= key then near = { key = key, waters = watersNear(here, world) } end
    for _, water in ipairs(near.waters) do
        local chance, seasonal = fishIn(water.place, item)
        if chance and water.place.catch_from <= skill then
            return { zone_id = water.zone_id, zone = water.zone, place = water.place.name, yards = water.yards,
                seasonal = seasonal or false }
        end
    end
    local best
    for zoneID, zone in pairs(data().zones) do
        for _, place in ipairs(zone.places or {}) do
            local chance, seasonal = fishIn(place, item)
            if chance and place.catch_from <= skill and (not best or place.catch_from < best.catch_from
                or place.catch_from == best.catch_from and zoneID < best.zone_id) then
                best = { zone_id = zoneID, zone = zone.name, place = place.name, catch_from = place.catch_from,
                    seasonal = seasonal or false, elsewhere = true }
            end
        end
    end
    return best
end

-- The lowest Fishing skill at which a fish bites in any water and that water's zone (the lowest map number on a tie),
-- or nil when no water gives it.
function FS.EasiestBite(item)
    local d, low, where, whereID = data(), nil, nil, nil
    if not d then return nil end
    for zoneID, zone in pairs(d.zones) do
        for _, place in ipairs(zone.places or {}) do
            if fishIn(place, item) and (not low or place.catch_from < low
                or place.catch_from == low and zoneID < whereID) then
                low, where, whereID = place.catch_from, zone.name, zoneID
            end
        end
    end
    return low, where
end

-- ---------------------------------------------------------------- for the world map (farm routes ticket 22)

-- Every water with its zone and its mark: the shore spot nearest the middle of its spots, so a mark always stands on
-- a real shore. Worked out once.
local waters
function FS.Waters()
    if waters then return waters end
    local d = data()
    if not d then return {} end
    waters = {}
    for zoneID, zone in pairs(d.zones) do
        for _, place in ipairs(zone.places or {}) do
            local spots, mx, my, n = place.spots or {}, 0, 0, 0
            for i = 1, #spots - 1, 2 do mx, my, n = mx + spots[i], my + spots[i + 1], n + 1 end
            if n > 0 then
                mx, my = mx / n, my / n
                local bx, by, bd
                for i = 1, #spots - 1, 2 do
                    local dd = (spots[i] - mx) ^ 2 + (spots[i + 1] - my) ^ 2
                    if not bd or dd < bd then bx, by, bd = spots[i], spots[i + 1], dd end
                end
                waters[#waters + 1] = { zone_id = zoneID, zone = zone.name, place = place, x = bx, y = by }
            end
        end
    end
    sort(waters, function(a, b)
        if a.zone_id ~= b.zone_id then return a.zone_id < b.zone_id end
        return a.place.name < b.place.name
    end)
    return waters
end

-- A fish's share of a water's catch ("25%"), or nil when it doesn't bite there.
function FS.Share(place, item)
    local chance = fishIn(place, item)
    return chance and percent(chance) or nil
end
FS.FishList = fishList
FS.PlaceName = placeName
FS.NameOf = nameOf

-- A water's shore spot nearest the player (same continent), else its mark: where a click on the map puts the pin.
function FS.NearestSpot(water, position, world)
    world = world or FS.DefaultWorld()
    local here = worldOf(position, world)
    local spots, bx, by, bd = water.place.spots or {}, water.x, water.y, nil
    if here then
        for i = 1, #spots - 1, 2 do
            local continent, x, y = read(world, water.zone_id, spots[i], spots[i + 1])
            if continent == here.continent and finite(x) and finite(y) then
                local dd = (x - here.x) ^ 2 + (y - here.y) ^ 2
                if not bd or dd < bd then bx, by, bd = spots[i], spots[i + 1], dd end
            end
        end
    end
    return bx, by
end
