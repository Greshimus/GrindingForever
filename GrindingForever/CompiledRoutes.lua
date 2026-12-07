-- The Farming tab's routes: GF's Farm route cards (FarmRoutes.lua) as route choices.
-- Every character sees the same cards in the same order for the same items: best items per hour first, distance only
-- between two cards showing the same figure, at most maxCards. Each card names the route and shows its items per
-- hour, mob levels (red when its lowest mob is above the character, still shown), up to three "also" drops and the
-- gathering profession it needs, or for a School circuit (ticket 09) the Fishing skill its schools need. Starting a card follows that card's own loop (Runtime.ResolveRoute).
local _, ns = ...
local R, F, K, N = ns.MaterialRoutes, ns.FarmingPlanner, ns.NavigationCompass, ns.NormalUI
local Runtime, Lookup = GrindingForeverRouteRuntime, ns.FarmRoutes
if not (R and F and K and N and Runtime and Runtime.ResolveRoute and Lookup) then return end

local CR = { maxMaterials = 4, maxCards = 10, revision = "farm-routes-20261207.2" }
ns.CompiledRoutes = CR
local abs, max, min, sqrt, huge = math.abs, math.max, math.min, math.sqrt, math.huge
local ipairs, type = ipairs, type
local sort, concat, format = table.sort, table.concat, string.format
local preview, frame
local WALKING = "walk"
local RED = "|cffc41e1e"
local GATHERING = { Herbalism = true, Mining = true, Skinning = true }
local zoneNames = {
    [1411]="Durotar",[1412]="Mulgore",[1413]="The Barrens",[1416]="Alterac Mountains",
    [1417]="Arathi Highlands",[1418]="Badlands",[1419]="Blasted Lands",[1420]="Tirisfal Glades",
    [1421]="Silverpine Forest",[1422]="Western Plaguelands",[1423]="Eastern Plaguelands",
    [1424]="Hillsbrad Foothills",[1425]="The Hinterlands",[1426]="Dun Morogh",[1427]="Searing Gorge",
    [1428]="Burning Steppes",[1429]="Elwynn Forest",[1430]="Deadwind Pass",[1431]="Duskwood",
    [1432]="Loch Modan",[1433]="Redridge Mountains",[1434]="Stranglethorn Vale",[1435]="Swamp of Sorrows",
    [1436]="Westfall",[1437]="Wetlands",[1438]="Teldrassil",[1439]="Darkshore",[1440]="Ashenvale",
    [1441]="Thousand Needles",[1442]="Stonetalon Mountains",[1443]="Desolace",[1444]="Feralas",
    [1445]="Dustwallow Marsh",[1446]="Tanaris",[1447]="Azshara",[1448]="Felwood",
    [1449]="Un'Goro Crater",[1450]="Moonglade",[1451]="Silithus",[1452]="Winterspring",
    [2482]="Mount Hyjal",[2521]="Zephras Isle",[2548]="Riverglades",[2652]="Shen'dralas",
}

local function read(fn, ...)
    if type(fn) ~= "function" then return end
    local ok, a, b, c = pcall(fn, ...)
    if ok then return a, b, c end
end

local function finite(value)
    return type(value) == "number" and value == value and abs(value) < huge
end

local function hasCoordinates(player)
    return type(player) == "table" and (player.status == nil or player.status == "available")
        and finite(player.mapID) and player.mapID > 0
        and finite(player.x) and player.x >= 0 and player.x <= 1
        and finite(player.y) and player.y >= 0 and player.y <= 1
end

local function position()
    local player = read(ns.Retail and ns.Retail.Client and ns.Retail.Client.PlayerPosition)
    if hasCoordinates(player) and player.status == "available" then return player end
end

function CR.CacheKey() return CR.revision end

local function resources(materials)
    if type(materials) ~= "table" or #materials < 1 or #materials > CR.maxMaterials then
        return nil, "Choose 1–4 materials per route."
    end
    local ids, seen = {}, {}
    for _, material in ipairs(materials) do
        if not material or not R.IsFarmOffering(material) or seen[material.id] then
            return nil, "The material selection changed. Choose the route again."
        end
        ids[#ids + 1], seen[material.id] = material.id, true
    end
    sort(ids)
    return ids
end

local function sameIDs(a, b)
    if #a ~= #b then return false end
    for i = 1, #a do if a[i] ~= b[i] then return false end end
    return true
end

local function materialNames(materials)
    local names = {}
    for _, material in ipairs(materials) do names[#names + 1] = material.name end
    return concat(names, ", ")
end

local function zoneDistance(mapID, player)
    if not player then return nil end
    if player.mapID == mapID then return 0 end
    local client = ns.Retail and ns.Retail.Client
    local a, x, y = read(client and client.WorldPosition, mapID, 50, 50)
    local b, px, py = read(client and client.WorldPosition, player.mapID, player.x * 100, player.y * 100)
    if a and a == b and finite(x) and finite(y) and finite(px) and finite(py) then
        return sqrt((x - px)^2 + (y - py)^2)
    end
end

-- Whether a chosen route is fished: a School circuit is (Main.lua's older start check asks; ticket 05 shows the skill
-- on the card but lets anyone start any route).
function CR.RequiresFishing(choice, _itemID)
    local card = type(choice) == "table" and choice.card
    return type(card) == "table" and card.kind == "school"
end

-- The Fishing skill a fish's schools need: the lowest in the per-school skill table (Main.lua puts it in F.meta by
-- school type). Pool positions read from the fishing data carry no skill (skillKnown false) and don't count.
local function schoolSkill(itemID)
    local best
    for _, meta in pairs(F.meta or {}) do
        if type(meta) == "table" and meta.kind == "Fishing" and meta.item == itemID and meta.skillKnown ~= false
            and type(meta.skill) == "number" then
            best = best and min(best, meta.skill) or meta.skill
        end
    end
    return best or 1
end

-- The highest skill each picked gathering profession needs ("Needs Herbalism 1, Mining 65"; "Needs Fishing 100" on a
-- School circuit), and the skills to check before the route starts.
local function skillsFor(materials, card)
    local required, kinds = {}, {}
    local school = type(card) == "table" and card.kind == "school"
    for _, material in ipairs(materials) do
        local kind = material.kind
        if kind ~= "Fishing" or school then
            local skill = kind == "Fishing" and schoolSkill(material.id) or material.skill or 1
            if (GATHERING[kind] or kind == "Fishing") and not required[kind] then kinds[#kinds + 1] = kind end
            required[kind] = max(required[kind] or 0, skill)
        end
    end
    sort(kinds)
    local parts = {}
    for i, kind in ipairs(kinds) do parts[i] = kind .. " " .. required[kind] end
    return required, #parts > 0 and ("Needs " .. concat(parts, ", ")) or nil
end

local function levelsText(card, level)
    local text = card.min_level == card.max_level and ("Level " .. card.min_level)
        or ("Levels " .. card.min_level .. "–" .. card.max_level)
    if card.min_level > level then return RED .. text .. " (above your level)|r", true end
    return text, false
end

-- What the card says under its title: items per hour (each pick's share for a mix), levels, profession, "also" drops,
-- and the shown items whose figure leans on a default drop chance no source confirms yet.
local function cardText(card, needs, level)
    local rate = format("%g an hour", card.items_per_hour)
    if #card.items > 1 then
        local each = {}
        for i, item in ipairs(card.items) do each[i] = format("%s %g", item.name or ("Item " .. item.item_id), item.items_per_hour) end
        rate = rate .. " (" .. concat(each, ", ") .. ")"
    end
    local levels, red = levelsText(card, level)
    local parts = { rate, levels }
    if needs then parts[#parts + 1] = needs end
    local text = concat(parts, " · ")
    if card.also_text then text = text .. "\n" .. card.also_text end
    if card.unconfirmed_text then text = text .. "\n" .. card.unconfirmed_text end
    return text, red
end

local function choiceFor(card, materials, ids, player)
    local required = skillsFor(materials, card)
    local reference = { compiledCircuit = true, compiledID = card.route_id, compiledProfile = WALKING,
        compiledResources = ids, compiledMaterials = materials, compiledCard = card, points = {}, mode = "loop",
        zone = zoneNames[card.zone_id], coveredItemIDs = ids, preserveStops = true, traced = true, travelTested = false }
    return { mapID = card.zone_id, materials = materials, start = 1, reference = reference, card = card,
        routeKind = "compiled-circuit", styleLabel = card.name, requiredSkills = required, score = card.rate,
        cost = card.yards, nearbyDistance = zoneDistance(card.zone_id, player) }
end

-- Best items per hour first; between two cards showing the same figure, the nearer; then map and route number.
local function better(a, b)
    if a.card.items_per_hour ~= b.card.items_per_hour then return a.card.items_per_hour > b.card.items_per_hour end
    local x, y = a.nearbyDistance or huge, b.nearbyDistance or huge
    if x ~= y then return x < y end
    return Lookup.ByRate(a.card, b.card)
end

-- Choices for cards, best first, only the best loop of each place; the first is the one the start flow takes.
local function ordered(cards, materials, ids, player)
    local all, choices, taken = {}, {}, {}
    for i, card in ipairs(cards) do all[i] = choiceFor(card, materials, ids, player) end
    sort(all, better)
    for _, choice in ipairs(all) do
        local place = choice.card.zone_id .. ":" .. (choice.card.place or ("route " .. choice.card.route_id))
        if not taken[place] then taken[place] = true; choices[#choices + 1] = choice end
    end
    if choices[1] then choices[1].recommendation = "Recommended" end
    return choices
end

-- The cards the Farming tab shows: {choice, rank, title, reason, red, card}, at most maxCards. Only these get their
-- full words ("also" drops, each pick's share).
local function shown(choices, materials)
    local level = read(UnitLevel, "player") or 1
    local rows = {}
    for i = 1, min(#choices, CR.maxCards) do
        local choice = choices[i]
        local card = Lookup.Fill(choice.card, choice.reference.compiledResources)
        local _, needs = skillsFor(materials, card)
        local text, red = cardText(card, needs, level)
        local title = i .. ". " .. card.name
        rows[i] = { choice = choice, rank = i, card = card, red = red, reason = text,
            title = red and (RED .. title .. "|r") or title }
    end
    return rows
end

-- Every zone's cards for a selection, unranked: what CR.Choices and CR.Shortlist share.
local function allCards(materials, player)
    local ids, why = resources(materials)
    if not ids then return nil, why end
    local cards = {}
    for _, zone in ipairs(Lookup.Zones(ids)) do
        for _, card in ipairs(Lookup.ZoneCards(ids, zone)) do cards[#cards + 1] = card end
    end
    local message = #cards == 0 and (#ids == 1 and Lookup.NO_ROUTE or Lookup.NO_LOOP) or nil
    return ordered(cards, materials, ids, hasCoordinates(player) and player or nil), message
end

-- Every route choice for the selection, best first (the start flow takes the first).
function CR.Choices(materials, player)
    local choices, why = allCards(materials, player)
    return choices or {}, why
end

-- The cards the Farming tab shows for a selection, or an empty list and the "no known loop" message.
function CR.Shortlist(materials, player)
    local choices, why = allCards(materials, player)
    if not choices or #choices == 0 then return {}, why end
    return shown(choices, materials)
end

-- The loop point nearest the player, in world yards when both maps share a continent, else on the same map.
local function nearestEntry(points, mapID)
    local player, nearest, best = position(), 1, nil
    if not player then return nearest end
    local client = ns.Retail and ns.Retail.Client
    local world, px, py = read(client and client.WorldPosition, player.mapID, player.x * 100, player.y * 100)
    local map, ox, oy = read(client and client.WorldPosition, mapID, 0, 0)
    local east, ex, ey = read(client and client.WorldPosition, mapID, 100, 0)
    local south, sx, sy = read(client and client.WorldPosition, mapID, 0, 100)
    local metric = map and map == world and east == map and south == map
        and finite(px) and finite(py) and finite(ox) and finite(oy) and finite(ex) and finite(ey) and finite(sx) and finite(sy)
    for i, point in ipairs(points) do
        local distance
        if metric then
            local x = ox + point[1] * (ex-ox)/100 + point[2] * (sx-ox)/100
            local y = oy + point[1] * (ey-oy)/100 + point[2] * (sy-oy)/100
            distance = (x-px)^2 + (y-py)^2
        elseif player.mapID == mapID then distance = (point[1]-player.x*100)^2 + (point[2]-player.y*100)^2 end
        if distance and (not best or distance < best) then nearest, best = i, distance end
    end
    return nearest
end

local function geometryMatches(copy, original)
    if #copy ~= #original - 1 then return false end
    for i, point in ipairs(copy) do
        if point[1] ~= original[i][1] or point[2] ~= original[i][2] then return false end
    end
    return true
end

function CR.PrepareChoice(choice)
    local ref = choice.reference
    local points, metadata = Runtime.ResolveRoute(choice.mapID, ref.compiledID)
    if not points then return false, metadata end
    if #points < 4 or #points > 513 or points[1][1] ~= points[#points][1] or points[1][2] ~= points[#points][2] then
        return false, "The route changed. Find routes again."
    end
    if #ref.points > 0 and not geometryMatches(ref.points, points) then return false, "The route changed. Find routes again." end
    if #ref.points == 0 then
        for i = 1, #points - 1 do ref.points[i] = { points[i][1], points[i][2] } end
    end
    ref.compiledMetadata = metadata
    choice.start = nearestEntry(ref.points, choice.mapID)
    return true
end

function CR.ValidateChoice(choice, materials)
    local ids, why = resources(materials)
    if not ids then return false, why end
    local ref = choice.reference
    if not zoneNames[choice.mapID] or not sameIDs(ids, ref.compiledResources or {}) then return false, "Selection changed. Find routes again." end
    if not Lookup.Card(ids, choice.mapID, ref.compiledID) then return false, "This route is unavailable. Find routes again." end
    return CR.PrepareChoice(choice)
end

function CR.ReleasePreview()
    if preview and (not F.route or F.route.reference ~= preview.reference) then preview.reference.points = {} end
    preview = nil
    Runtime.ClearActiveZone()
end

function CR.FocusPreview(choice)
    CR.ReleasePreview()
    if not choice then return true end
    local ok, why = CR.ValidateChoice(choice, choice.materials)
    if not ok then return false, why end
    preview = choice
    return true
end

local function ensureFrame()
    if frame then return frame end
    frame = CreateFrame("Frame")
    frame:Hide()
    return frame
end

-- Looks one zone a frame, then hands the Farming tab the ranked cards (or the "no known loop" message).
function CR.FindRoutes(browser, present)
    local ids, why = resources(browser.selected)
    if not ids then browser.error = why; R.Fill(); return false end
    if browser.routing then return false end
    if read(IsInInstance) then
        browser.error = "Choose an outdoor location to find routes."; R.Fill(); return false
    end
    local player = position()
    CR.ReleasePreview()
    browser.CancelRoutePreparation()
    browser.CloseYields()
    browser.routeError, browser.focusedRoute, K.confirmed = nil, nil, nil
    browser.routeSelectionNames = {}
    for _, material in ipairs(browser.selected) do browser.routeSelectionNames[#browser.routeSelectionNames + 1] = material.name end
    local materials = browser.selected
    local job = { compiled = true, materials = materials, maps = Lookup.Zones(ids), cursor = 1, cards = {}, worker = ensureFrame() }
    browser.routeJob, browser.routing = job, true
    R.Fill()
    job.worker:SetScript("OnUpdate", function()
        if job.cancelled or browser.routeJob ~= job then job.worker:SetScript("OnUpdate", nil); job.worker:Hide(); return end
        local mapID = job.maps[job.cursor]
        if mapID then
            for _, card in ipairs(Lookup.ZoneCards(ids, mapID)) do job.cards[#job.cards + 1] = card end
            job.cursor = job.cursor + 1
            return
        end
        job.worker:SetScript("OnUpdate", nil); job.worker:Hide()
        local choices = ordered(job.cards, materials, ids, player)
        if #choices == 0 then browser.routeError = #ids == 1 and Lookup.NO_ROUTE or Lookup.NO_LOOP end
        present(choices, shown(choices, materials))
    end)
    job.worker:Show()
    return true
end

local function decorate(route, choice)
    if not route then return end
    route.reference, route.compiledCircuit = choice.reference, true
    route.multiMaterials = #choice.materials > 1 and choice.materials or nil
    local card = choice.reference.compiledCard
    if card then Lookup.Fill(card, choice.reference.compiledResources) end
    local verb = card and card.kind == "school" and "Fish " or "Gather "
    local body = verb .. materialNames(choice.materials) .. (verb == "Fish " and " at each school." or ".")
    if card then body = body .. " " .. format("%g an hour.", card.items_per_hour) .. (card.also_text and (" " .. card.also_text .. ".") or "") end
    route.compiledStepIDs = {}
    for _, step in ipairs(route.steps) do
        step.title = card and card.name or (choice.reference.zone .. " Farming Route"); step.body = body
        route.compiledStepIDs[step.id] = true
    end
    if ns.CompiledNavigation then ns.CompiledNavigation.Reset(route) end
end

local originalStart, originalStop = F.Start, F.Stop
function F.Start(...)
    local previous = F.route
    local choice = R.request
    if choice and choice.reference.compiledCircuit then
        local ok, why = CR.ValidateChoice(choice, choice.materials)
        if not ok then return false, why end
    end
    local ok, why = originalStart(...)
    if ok and choice and choice.reference.compiledCircuit then decorate(F.route, choice) end
    if ok and previous and previous.compiledCircuit and previous.reference ~= F.route.reference then
        previous.reference.points = {}
    elseif not ok and choice and choice.reference.compiledCircuit
        and (not previous or previous.reference ~= choice.reference) and preview ~= choice then
        choice.reference.points = {}; Runtime.ClearActiveZone()
    end
    return ok, why
end
function F.Stop(...)
    local old = F.route
    local result = originalStop(...)
    if old and old.compiledCircuit then
        if ns.CompiledNavigation then ns.CompiledNavigation.Release(old) end
        CR.ReleasePreview()
        old.reference.points = {}
    end
    return result
end

local originalAdvance = F.Advance
function F.Advance(...)
    local route = F.route
    if route and route.compiledCircuit and ns.CompiledNavigation then
        local ok = ns.CompiledNavigation.Skip(route)
        if not ok then return false end
    end
    return originalAdvance(...)
end

local originalRecommend = R.Recommend
function R.Recommend(material)
    if not material or not R.IsFarmOffering(material) then return originalRecommend(material) end
    local choices, why = CR.Choices({material}, position())
    local choice = choices[1]
    if not choice then return nil, why or Lookup.NO_ROUTE end
    local ok, reason = CR.PrepareChoice(choice)
    return ok and choice or nil, reason
end

function R.Start(material, target)
    if not material then return false, "Choose a resource." end
    local valid, why = R.ValidateStartMaterials({material})
    if not valid then return false, why end
    local choice, reason = R.Recommend(material)
    if not choice then return false, reason end
    valid, why = R.ValidateStartMaterials({material}, choice, true)
    if not valid then choice.reference.points = {}; Runtime.ClearActiveZone(); return false, why end
    local count = read(C_Item and C_Item.GetItemCount or GetItemCount, material.id, false) or 0
    R.request = choice
    local called, ok, err = pcall(F.Start, material.kind, material.id, target or count + 20)
    R.request = nil
    if not called then error(ok, 0) end
    if ok then N.Refresh() end
    return ok, err
end

local originalSelectionStart = R.StartSelection
function R.StartSelection(...)
    local ok, why = originalSelectionStart(...)
    local route = F.route
    if ok and route and route.reference and route.reference.compiledCircuit then
        decorate(route, {reference=route.reference, materials=route.reference.compiledMaterials})
    end
    return ok, why
end
