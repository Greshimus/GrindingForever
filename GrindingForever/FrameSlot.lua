-- One heavy piece of GF's work per frame (live-audit 65).
-- A performance capture while levelling (2026-12-17) showed GF's heavy jobs landing in the same frame by chance: the
-- event refresh (a snapshot of the character and a redraw of the step list), the reminder check after a buff or combat
-- change, the recipe-vendor check and a slice of a plan being built each run from timers of their own, so up to 44 ms of
-- GF work fell in one frame. Here they share one slot per frame:
--   * K.Take(name): the frame is free, so this job runs now and has the frame; false when another heavy job already ran
--     in this frame: the job keeps its pending state and asks again next frame.
--   * K.Mark(name): heavy work that ran anyway (a redraw after a click) has the frame, so a timer's job waits.
--   * K.Later(key, fn): work that may wait, such as a redraw of a list that hasn't changed, runs in the next free frame;
--     one per key (asking again before it has run changes nothing).
--   * K.Slice(key, fn, done, valid): fn runs a few ms per free frame (K.SLICE_MS), pausing at E.PlanPause, the pause
--     points a plan built in slices already uses. done(results) follows when it finishes. valid() is asked before each
--     slice: false drops the job (abandoned(); nothing it worked out is used).
-- A frame is told by GetTime(), which the game keeps the same for the whole frame. Offline (no GetTime, or a frame timer
-- that has not run yet) every job runs at once, as before.
local _, ns = ...
local K = {}
ns.FrameSlot = K

K.SLICE_MS = 4
K.stats = {taken = 0, waited = 0, later = 0, slices = 0, sliced = 0, abandoned = 0, maxSliceMS = 0}

local usedAt, usedBy
local queue, queued = {}, {}
local slices = {}
local current, sliceStart
local running, yield, resume, status, create = coroutine.running, coroutine.yield, coroutine.resume, coroutine.status, coroutine.create

-- Frames count only once the frame timer below has run: a clock that never moves (no frames drawn) would otherwise
-- hold every job back for good.
local ticking = false
local function frameID()
    if not ticking then return nil end
    local fn = GetTime
    if type(fn) ~= 'function' then return nil end
    local ok, value = pcall(fn)
    if ok and type(value) == 'number' then return value end
end
function K.clock()
    local fn = debugprofilestop
    return type(fn) == 'function' and fn() or 0
end

-- Who has this frame, or nil.
function K.Owner()
    local f = frameID()
    if f ~= nil and usedAt == f then return usedBy end
end
function K.Busy() return K.Owner() ~= nil end
function K.Take(name)
    local f = frameID()
    if f == nil then return true end
    if usedAt == f then K.stats.waited = K.stats.waited + 1; return false end
    usedAt, usedBy = f, name or '?'
    K.stats.taken = K.stats.taken + 1
    return true
end
function K.Mark(name)
    local f = frameID()
    if f ~= nil and usedAt ~= f then usedAt, usedBy = f, name or '?' end
end

local function report(err)
    local handler = type(geterrorhandler) == 'function' and geterrorhandler()
    if handler then handler(err) else error(err, 0) end
end

-- Work that may wait for a free frame.
function K.Later(key, fn)
    if frameID() == nil then return fn() end
    if queued[key] then queued[key] = fn; return end
    queued[key] = fn
    queue[#queue + 1] = key
    K.stats.later = K.stats.later + 1
end
function K.Pending(key) return queued[key] ~= nil or slices[key] ~= nil end

-- Where a sliced job may stop for this frame (E.PlanPause; nothing outside one of these jobs).
function K.Pause()
    if not sliceStart or current == nil or running() ~= current then return end
    if K.clock() - sliceStart >= K.SLICE_MS then yield() end
end

local function pack(...) return {n = select('#', ...), ...} end
local function finish(job, values)
    slices[job.key] = nil
    if not values[1] then report(values[2]) return end
    if job.done then job.done(unpack(values, 2, values.n)) end
end
-- One slice of a job: false while it has more to do.
local function runSlice(job, budget)
    if job.valid and not job.valid() then
        slices[job.key] = nil
        K.stats.abandoned = K.stats.abandoned + 1
        if job.abandoned then job.abandoned() end
        return true
    end
    current, sliceStart = job.thread, budget and K.clock() or nil
    local began = K.clock()
    local values = pack(resume(job.thread))
    current, sliceStart = nil, nil
    local ms = K.clock() - began
    K.stats.slices = K.stats.slices + 1
    if ms > K.stats.maxSliceMS then K.stats.maxSliceMS = ms end
    if not values[1] or status(job.thread) == 'dead' then finish(job, values) return true end
    return false
end
K.RunSlice = runSlice

function K.Slice(key, fn, done, valid, abandoned)
    if slices[key] then return false end
    local job = {key = key, done = done, valid = valid, abandoned = abandoned}
    job.thread = create(fn)
    K.stats.sliced = K.stats.sliced + 1
    if frameID() == nil or type(debugprofilestop) ~= 'function' then
        -- Offline: all at once, as before.
        slices[key] = job
        K.RunSlice(job, nil)
        return true
    end
    slices[key] = job
    queue[#queue + 1] = job
    return true
end

-- The next waiting piece in a free frame (the frame timer calls it).
function K.Step()
    -- A sliced job dropped meanwhile leaves its place in the queue: skip it.
    while type(queue[1]) == 'table' and slices[queue[1].key] ~= queue[1] do table.remove(queue, 1) end
    if #queue == 0 then return end
    if not K.Take('frame-slot') then return end
    local entry = table.remove(queue, 1)
    if type(entry) == 'table' then
        local job = entry
        if not K.RunSlice(job, true) then queue[#queue + 1] = job end
        usedBy = 'slice:' .. job.key
    else
        local fn = queued[entry]
        queued[entry] = nil
        usedBy = 'later:' .. entry
        if fn then
            local ok, err = pcall(fn)
            if not ok then report(err) end
        end
    end
end

if type(CreateFrame) == 'function' then
    local ok, driver = pcall(CreateFrame, 'Frame')
    if ok and driver and driver.SetScript then driver:SetScript('OnUpdate', function() ticking = true; K.Step() end) end
end

-- ---------------------------------------------------------------- hooks (before PlanSlices.lua, after every window
-- and planner wrapper)
local E, N = ns.Forever, ns.NormalUI
-- A step-list redraw has the frame: a timer's job waits for the next one.
if N and type(N.Refresh) == 'function' then
    local draw = N.Refresh
    N.Refresh = function(...)
        K.Mark('redraw')
        return draw(...)
    end
end
-- E.PlanPause pauses a plan built in slices and a job sliced here: PlanSlices.lua (loaded next) joins the two.
