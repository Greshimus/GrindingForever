local _, ns = ...
local Navigation = {}
ns.CompiledNavigation = Navigation

local abs, floor, max, min, sqrt = math.abs, math.floor, math.max, math.min, math.sqrt
local clock = GetTimePreciseSec or GetTime
local current, revision = nil, 0
local INTERVAL, MIN_MOVE2 = .2, 1
local REJOIN_DISTANCE, FOLLOW_DISTANCE = 24, 12
local REACQUIRE_DISTANCE, REACQUIRE_DELAY, TELEPORT_DISTANCE = 80, 2, 250

local function finite(value)
    return type(value) == "number" and value == value and abs(value) < math.huge
end

local function read(fn, ...)
    if type(fn) ~= "function" then return end
    local ok, a, b, c = pcall(fn, ...)
    if ok then return a, b, c end
end

local function now()
    local value = read(clock)
    return finite(value) and value or 0
end

local function change(state)
    revision = revision + 1
    state.revision = revision
end

local function unavailable(state, status)
    if state.visible or state.info.status ~= status then change(state) end
    state.visible, state.needsAcquire, state.info.status = false, true, status
    return nil, state.revision, state.info
end

local function metric(client, mapID)
    local frame, x, y = read(client.WorldPosition, mapID, 0, 0)
    local east, ex, ey = read(client.WorldPosition, mapID, 100, 0)
    local south, sx, sy = read(client.WorldPosition, mapID, 0, 100)
    if frame == nil or east ~= frame or south ~= frame
        or not (finite(x) and finite(y) and finite(ex) and finite(ey) and finite(sx) and finite(sy)) then return end
    ex, ey, sx, sy = (ex - x) / 100, (ey - y) / 100, (sx - x) / 100, (sy - y) / 100
    local determinant = ex * sy - ey * sx
    if not (finite(ex) and finite(ey) and finite(sx) and finite(sy) and finite(determinant))
        or abs(determinant) < .000001 then return end
    return { frame = frame, x = x, y = y, xx = ex, xy = ey, yx = sx, yy = sy }
end

local function world(at, x, y)
    return at.x + x * at.xx + y * at.yx, at.y + x * at.xy + y * at.yy
end

local function build(route, client)
    local ref = route.reference
    local state = { route = route, ref = ref, points = ref.points, profile = ref.compiledProfile,
        provider = client.WorldPosition, positionProvider = client.PlayerPosition, client = client,
        info = { status = "initializing", approachVerified = false }, target = {}, revision = revision,
        vertices = {}, starts = {}, lengths = {}, total = 0, needsAcquire = true }
    local mapID = route.mapID or ref.mapID
    if not mapID and route.steps and route.steps[1] and route.steps[1].destination then
        mapID = route.steps[1].destination.mapID
    end
    state.mapID = mapID
    if type(mapID) ~= "number" or type(ref.points) ~= "table" or #ref.points < 3 or #ref.points > 20000 then
        state.error = "invalid_geometry"
        return state
    end
    state.metric = metric(client, mapID)
    if not state.metric then state.error = "metric_unavailable"; return state end
    for i, point in ipairs(ref.points) do
        if type(point) ~= "table" or not finite(point[1]) or not finite(point[2])
            or point[1] < 0 or point[1] > 100 or point[2] < 0 or point[2] > 100 then
            state.error = "invalid_geometry"
            return state
        end
        local x, y = world(state.metric, point[1], point[2])
        state.vertices[i] = { x, y }
    end
    for i, point in ipairs(state.vertices) do
        local following = state.vertices[i % #state.vertices + 1]
        local dx, dy = following[1] - point[1], following[2] - point[2]
        local length = sqrt(dx * dx + dy * dy)
        if not finite(length) or length < .000001 then state.error = "invalid_geometry"; return state end
        state.starts[i], state.lengths[i] = state.total, length
        state.total = state.total + length
    end
    state.info.totalUnits = state.total
    state.target.mapID, state.target.zone = mapID, ref.zone
    return state
end

local function project(state, index, x, y)
    local a, b = state.vertices[index], state.vertices[index % #state.vertices + 1]
    local dx, dy = b[1] - a[1], b[2] - a[2]
    local t = min(1, max(0, ((x - a[1]) * dx + (y - a[2]) * dy) / state.lengths[index]^2))
    local px, py = a[1] + t * dx, a[2] + t * dy
    return (x - px)^2 + (y - py)^2, t
end

local function acquire(state, x, y)
    local bestDistance, bestArc = math.huge, 0
    for i = 1, #state.vertices do
        local distance, t = project(state, i, x, y)
        local arc = state.starts[i] + t * state.lengths[i]
        if distance < bestDistance - .000001 or abs(distance - bestDistance) <= .000001 and arc < bestArc then
            bestDistance, bestArc = distance, arc
        end
    end
    state.progress, state.needsAcquire, state.straySince, state.skipSegment = bestArc, false, nil, nil
    state.joining = bestDistance > FOLLOW_DISTANCE^2
    state.info.reacquired = state.initialized == true
    state.initialized = true
    return bestDistance
end

local function locate(state, progress)
    local along = progress % state.total
    local first, last = 1, #state.starts
    while first < last do
        local middle = floor((first + last + 1) / 2)
        if state.starts[middle] <= along + .000001 then first = middle else last = middle - 1 end
    end
    if along >= state.starts[first] + state.lengths[first] - .000001 then
        return first % #state.starts + 1, 0
    end
    return first, max(0, min(1, (along - state.starts[first]) / state.lengths[first]))
end

local function advance(state, x, y, moved)
    local index, fraction = locate(state, state.progress)
    local start = state.progress - fraction * state.lengths[index]
    local limit = state.progress + max(36, min(160, moved * 2 + 16))
    local bestDistance, bestArc, bestScore = math.huge, state.progress, math.huge
    local checked = 0
    repeat
        local distance, t = project(state, index, x, y)
        local arc = max(state.progress, start + t * state.lengths[index])
        if arc <= limit then
            local clamped = (arc - start) / state.lengths[index]
            if clamped > t then
                local a, b = state.vertices[index], state.vertices[index % #state.vertices + 1]
                local px, py = a[1] + clamped * (b[1] - a[1]), a[2] + clamped * (b[2] - a[2])
                distance = (x - px)^2 + (y - py)^2
            end
            local score = distance + (arc - state.progress)^2 * .25
            if score < bestScore then bestDistance, bestArc, bestScore = distance, arc, score end
        end
        start = start + state.lengths[index]
        index, checked = index % #state.vertices + 1, checked + 1
    until start > limit or checked >= #state.vertices
    local remaining = state.total - bestArc % state.total
    state.progress = remaining < .000001 and bestArc + remaining or bestArc
    return bestDistance
end

local function target(state, distance)
    local index, t = locate(state, state.progress)
    local following = index % #state.points + 1
    local a, b = state.points[index], state.points[following]
    if state.skipSegment == index then state.joining = false
    elseif state.joining then state.joining = distance > FOLLOW_DISTANCE^2
    else state.joining = distance > REJOIN_DISTANCE^2 end
    local x, y = b[1], b[2]
    local status = state.joining and "join_circuit" or "following"
    if state.joining then x, y = a[1] + t * (b[1] - a[1]), a[2] + t * (b[2] - a[2]) end
    if not state.visible or state.target.x ~= x or state.target.y ~= y or state.info.status ~= status then change(state) end
    state.target.x, state.target.y = x, y
    if not state.target.name or state.info.status ~= status then
        state.target.name = (state.joining and "Join " or "Follow ") .. (state.ref.zone or "farming") .. " circuit"
    end
    state.visible = true
    local info = state.info
    info.status, info.segmentIndex, info.nextWaypointIndex = status, index, following
    info.manualSkip = state.skipSegment == index
    info.progressUnits, info.lap = state.progress, floor(state.progress / state.total)
    info.offsetUnits = sqrt(distance)
    return state.target, state.revision, info
end

function Navigation.GetTarget(route)
    route = route or ns.FarmingPlanner and ns.FarmingPlanner.route
    local ref = route and route.reference
    local client = ns.Retail and ns.Retail.Client
    if not (route and route.compiledCircuit and ref and ref.compiledCircuit and client) then
        if current then Navigation.Release() end
        return nil
    end
    local time, state = now(), current
    if not state or state.route ~= route or state.ref ~= ref or state.points ~= ref.points
        or state.profile ~= ref.compiledProfile or state.client ~= client
        or state.provider ~= client.WorldPosition or state.positionProvider ~= client.PlayerPosition then
        state = build(route, client)
        state.retryAt = time + 1
        current = state
    end
    if state.error == "metric_unavailable" and time >= state.retryAt then
        state = build(route, client)
        state.retryAt = time + 1
        current = state
    end
    if state.error then return unavailable(state, state.error) end
    if state.lastCall and time >= state.lastCall and time - state.lastCall < INTERVAL then
        return state.visible and state.target or nil, state.revision, state.info
    end
    state.lastCall = time
    local position = read(client.PlayerPosition)
    if type(position) ~= "table" or position.status ~= "available" or not finite(position.x) or not finite(position.y)
        or position.x < 0 or position.x > 1 or position.y < 0 or position.y > 1 then
        return unavailable(state, "position_unavailable")
    end
    local x, y
    if position.mapID == state.mapID then
        x, y = world(state.metric, position.x * 100, position.y * 100)
    else
        local frame
        frame, x, y = read(client.WorldPosition, position.mapID, position.x * 100, position.y * 100)
        if frame == nil or not finite(x) or not finite(y) then return unavailable(state, "position_unavailable") end
        if frame ~= state.metric.frame then return unavailable(state, "incompatible_native_frame") end
    end
    if not finite(x) or not finite(y) then return unavailable(state, "position_unavailable") end
    if state.playerMapID and state.playerMapID ~= position.mapID then state.needsAcquire = true end
    state.playerMapID, state.info.playerMapID = position.mapID, position.mapID
    local moved2 = state.x and (x - state.x)^2 + (y - state.y)^2 or math.huge
    if not state.needsAcquire and moved2 < MIN_MOVE2 and state.lastUpdate and time >= state.lastUpdate
        and time - state.lastUpdate < 1 then return state.target, state.revision, state.info end
    local previousTime = state.lastUpdate
    state.x, state.y, state.lastUpdate = x, y, time
    local distance
    if state.needsAcquire or moved2 > TELEPORT_DISTANCE^2 or previousTime and time - previousTime > 8 then
        distance = acquire(state, x, y)
    else
        state.info.reacquired = false
        distance = advance(state, x, y, sqrt(moved2))
        if state.skipSegment then
            local index = locate(state, state.progress)
            if index ~= state.skipSegment or distance <= FOLLOW_DISTANCE^2 then state.skipSegment = nil end
        end
        if distance > REACQUIRE_DISTANCE^2 and not state.skipSegment then
            state.straySince = state.straySince or time
            if time - state.straySince >= REACQUIRE_DELAY then distance = acquire(state, x, y) end
        else state.straySince = nil end
    end
    return target(state, distance)
end

function Navigation.Skip(route)
    route = route or ns.FarmingPlanner and ns.FarmingPlanner.route
    local destination, _, info = Navigation.GetTarget(route)
    local state = current
    if not destination or not state or state.route ~= route then
        return false, info and info.status or "No active compiled target."
    end
    local index, t = locate(state, state.progress)
    state.progress = state.progress + (1 - t) * state.lengths[index]
    state.skipSegment = index % #state.points + 1
    state.straySince, state.joining, state.info.reacquired = nil, false, false
    local at = state.vertices[state.skipSegment]
    target(state, (state.x - at[1])^2 + (state.y - at[2])^2)
    return true
end

function Navigation.Reset(route)
    if not route or not current or current.route == route then current = nil; revision = revision + 1 end
end

function Navigation.Release(route)
    Navigation.Reset(route)
end
