local _, ns = ...
local R, F, K, N = ns.MaterialRoutes, ns.FarmingPlanner, ns.NavigationCompass, ns.NormalUI
local Runtime = GrindingForeverRouteRuntime
if not (R and F and K and N and Runtime and Runtime.InspectSelection) then return end

local CR = { maxMaterials = 4, revision = "world-routes-20261128.3" }
ns.CompiledRoutes = CR
local abs, max, sqrt = math.abs, math.max, math.sqrt
local sort, concat = table.sort, table.concat
local preview, frame
local WALKING = "walk"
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
    return type(value) == "number" and value == value and abs(value) < math.huge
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

function CR.WarningText(metadata, compact)
    local parts = { string.format("Walking · %.0f yd · %.1f%% water", metadata.total_units, metadata.water_pct) }
    if metadata.offline_candidate then parts[#parts + 1] = "Offline-tested creature-drop circuit." end
    if metadata.pool_approaches and #metadata.pool_approaches > 0 then
        parts[#parts + 1] = "Pool approach unverified."
    elseif metadata.has_provisional_stops then parts[#parts + 1] = "Some source approaches unverified." end
    if metadata.has_source_references then parts[#parts + 1] = "Uses Classic skinning references; Forever yields unverified." end
    if metadata.max_swim_units > 0 then parts[#parts + 1] = string.format("Longest swim: %.0f yd.", metadata.max_swim_units) end
    if metadata.season_dependent then parts[#parts + 1] = "Seasonal source." end
    if metadata.source_skill_notes then parts[#parts + 1] = metadata.source_skill_notes end
    if metadata.source_method_notes then parts[#parts + 1] = metadata.source_method_notes end
    if not compact then parts[#parts + 1] = "Terrain model checked; combat access and harvest reach untested." end
    return concat(parts, " ")
end

local function scoresFor(materials)
    local scores = {}
    for _, material in ipairs(materials) do
        for _, row in ipairs(Runtime.GetCandidateZones(material.id, WALKING) or {}) do
            local record = scores[row.zone_id] or { score = 0, count = 0 }
            scores[row.zone_id] = record
            record.score, record.count = record.score + row.score, record.count + 1
        end
    end
    return scores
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

local function poolItem(metadata, itemID)
    for _, stop in ipairs(metadata.pool_approaches or {}) do
        if stop.item_id == itemID then return true end
    end
    return false
end

function CR.RequiresFishing(choice, itemID)
    local ref = choice and choice.reference
    local metadata = ref and ref.compiledCircuit and ref.compiledMetadata
    return not metadata or poolItem(metadata, itemID)
end

local function applySourceSkills(mapID, metadata, materials, required)
    local zone = GrindingForeverRouteSkills and GrindingForeverRouteSkills[mapID]
    local records = zone and zone[metadata.route_id]
    local notes, seen, drops = {}, {}, {}
    for _, material in ipairs(materials) do
        if material.kind == "Fishing" and not poolItem(metadata, material.id) then drops[#drops + 1] = material.name end
        local row = records and records[material.id]
        if row then
            if row.complete and not row.ambiguous then required[row.kind] = max(required[row.kind] or 0, row.minRank) end
            if (row.maxRank > (required[row.kind] or 0) or not row.complete or row.ambiguous) and not seen[row.kind] then
                seen[row.kind] = true
                notes[#notes + 1] = string.format("Some recorded sources need %s %d; verify the deposit.", row.kind, row.maxRank)
            end
        end
    end
    metadata.source_skill_notes = #notes > 0 and concat(notes, " ") or nil
    metadata.source_method_notes = #drops > 0 and "Creature-drop source: " .. concat(drops, ", ") .. "." or nil
end

local function choiceFor(mapID, materials, ids, player, scores)
    local metadata = Runtime.InspectSelection(mapID, ids, WALKING)
    if not metadata then return end
    local scoreRow = scores[mapID]
    local score = scoreRow and scoreRow.score / scoreRow.count or 1 / (1 + metadata.total_units / 1000)
    if metadata.route_kind == "compact_farm" then score = score * .75 end
    if metadata.has_provisional_stops then score = score * .8 end
    local required = {}
    for _, material in ipairs(materials) do
        if material.kind ~= "Fishing" or poolItem(metadata, material.id) then
            required[material.kind] = max(required[material.kind] or 0, material.skill or 1)
        end
    end
    applySourceSkills(mapID, metadata, materials, required)
    local reference = { compiledCircuit = true, compiledID = metadata.route_id, compiledProfile = WALKING,
        compiledResources = ids, compiledMaterials = materials, compiledMetadata = metadata, points = {}, mode = "loop", zone = zoneNames[mapID],
        coveredItemIDs = ids, preserveStops = true, traced = true, travelTested = false }
    return { mapID = mapID, materials = materials, start = 1, reference = reference,
        routeKind = "compiled-circuit", styleLabel = metadata.route_kind == "compact_farm" and "Local farm" or "Farming circuit",
        requiredSkills = required, score = score, cost = metadata.total_units, nearbyDistance = zoneDistance(mapID, player) }
end

local function rankChoices(choices)
    local preferBroad = false
    for _, choice in ipairs(choices) do
        if choice.reference.compiledMetadata.has_source_references then preferBroad = true; break end
    end
    sort(choices, function(a, b)
        local am, bm = a.reference.compiledMetadata, b.reference.compiledMetadata
        if preferBroad then
            local ab, bb = am.route_kind == "broad_circuit", bm.route_kind == "broad_circuit"
            if ab ~= bb then return ab end
        end
        if a.score ~= b.score then return a.score > b.score end
        if a.cost ~= b.cost then return a.cost < b.cost end
        return a.mapID < b.mapID
    end)
    local rows, used = {}, {}
    local function add(choice)
        if choice and not used[choice.mapID] and #rows < 4 then
            used[choice.mapID] = true
            rows[#rows + 1] = { choice = choice, rank = #rows + 1,
                reason = choice.styleLabel .. ". " .. CR.WarningText(choice.reference.compiledMetadata, true) }
        end
    end
    add(choices[1])
    local nearby = {}
    for i = 2, #choices do nearby[#nearby + 1] = choices[i] end
    sort(nearby, function(a, b)
        local x, y = a.nearbyDistance or math.huge, b.nearbyDistance or math.huge
        return x ~= y and x < y or x == y and (a.score ~= b.score and a.score > b.score or a.score == b.score and a.mapID < b.mapID)
    end)
    for _, choice in ipairs(nearby) do add(choice) end
    if choices[1] then choices[1].recommendation = "Recommended" end
    return rows
end

function CR.Choices(materials, player)
    local ids, why = resources(materials)
    if not ids then return {}, why end
    if not hasCoordinates(player) then player = nil end
    local choices, scores = {}, scoresFor(materials)
    for _, mapID in ipairs(Runtime.GetRegisteredZoneIDs()) do
        local choice = choiceFor(mapID, materials, ids, player, scores)
        if choice then choices[#choices + 1] = choice end
    end
    rankChoices(choices)
    return choices
end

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
    local points, metadata = Runtime.Resolve(choice.mapID, ref.compiledResources, WALKING)
    if not points then return false, metadata end
    if metadata.route_id ~= ref.compiledID or #points < 4 or #points > 513
        or points[1][1] ~= points[#points][1] or points[1][2] ~= points[#points][2] then
        return false, "The compiled route changed. Find routes again."
    end
    if #ref.points > 0 and not geometryMatches(ref.points, points) then return false, "Compiled route geometry changed." end
    if #ref.points == 0 then
        for i = 1, #points - 1 do ref.points[i] = { points[i][1], points[i][2] } end
    end
    ref.compiledMetadata = metadata
    applySourceSkills(choice.mapID, metadata, choice.materials, choice.requiredSkills)
    choice.start = nearestEntry(ref.points, choice.mapID)
    return true
end

function CR.ValidateChoice(choice, materials)
    local ids, why = resources(materials)
    if not ids then return false, why end
    local ref = choice.reference
    if not zoneNames[choice.mapID] or not sameIDs(ids, ref.compiledResources or {}) then return false, "Selection changed. Find routes again." end
    local metadata = Runtime.InspectSelection(choice.mapID, ids, WALKING)
    if not metadata or metadata.route_id ~= ref.compiledID then return false, "This compiled selection is unavailable." end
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
    local job = { compiled = true, materials = browser.selected, maps = Runtime.GetRegisteredZoneIDs(),
        cursor = 1, choices = {}, worker = ensureFrame(), scores = scoresFor(browser.selected) }
    browser.routeJob, browser.routing = job, true
    R.Fill()
    job.worker:SetScript("OnUpdate", function()
        if job.cancelled or browser.routeJob ~= job then job.worker:SetScript("OnUpdate", nil); job.worker:Hide(); return end
        local mapID = job.maps[job.cursor]
        if mapID then
            local choice = choiceFor(mapID, job.materials, ids, player, job.scores)
            if choice then job.choices[#job.choices + 1] = choice end
            job.cursor = job.cursor + 1
            return
        end
        job.worker:SetScript("OnUpdate", nil); job.worker:Hide()
        present(job.choices, rankChoices(job.choices))
    end)
    job.worker:Show()
    return true
end

local function decorate(route, choice)
    if not route then return end
    route.reference, route.compiledCircuit = choice.reference, true
    route.multiMaterials = #choice.materials > 1 and choice.materials or nil
    local body = "Gather " .. materialNames(choice.materials) .. ". " .. CR.WarningText(choice.reference.compiledMetadata)
    route.compiledStepIDs = {}
    for _, step in ipairs(route.steps) do
        step.title = choice.reference.zone .. " Farming Route"; step.body = body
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
    if not choice then return nil, why or "No compiled circuit for this material." end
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
