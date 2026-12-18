-- Plan rebuilds a few milliseconds per frame (live-audit 30, part 2 of 3; owner's answers of 2026-12-15).
-- A whole rebuild took 120-140 ms in one frame (perf captures, 2026-12-14). Here it runs in a coroutine with a budget per
-- frame, like the Road to 60 (QuestRoadmap.lua): the build pauses at S.Pause() once the frame's budget is spent and goes
-- on in the next frame. The rules:
--   * The player keeps seeing the current step list, unchanged, until the new one is complete; then it swaps in whole.
--     Between slices the plan's own fields (HELD below) hold the old plan again and the step list is not redrawn, so
--     a click, the gate or the objective tracker never sees a plan part-way.
--   * A rebuild asked for before the build has begun joins it; one asked for while it is under way queues one more,
--     built from the newest state once the first has swapped in. Never two at once.
--   * A caller that needs the plan now (a click that reads the new list straight away) finishes the build at once.
--   * The plan is the same as the one-frame build: the same code runs, only paused between its steps.
--   * A failing plan is paused (Plan paused, live-audit 16) exactly as before: S.Pcall is a pcall the pauses pass through.
-- Lua 5.1 cannot pause inside a pcall, a sort, a metamethod or a gsub callback: S.Pause() is only ever called where none
-- of those is under way (in the planner's own loops and between its stages), and S.Pcall stands in for the planner's
-- pcalls on the way. Outside a sliced build S.Pause() does nothing, so offline replays and other callers are unchanged.
local _, ns = ...
local S = {}
ns.PlanSlices = S
local running, yield, resume, status, create = coroutine.running, coroutine.yield, coroutine.resume, coroutine.status, coroutine.create
local pcall, unpack, select, ipairs = pcall, unpack, select, ipairs
-- The fields a build writes part-way that the rest of GF reads every frame: {module in ns, field}.
local HELD = {{'ProfessionGuide', 'steps'}, {'ProfessionGuide', 'firstPending'}, {'Forever', 'route'},
    {'Forever', 'collections'}, {'ForeverData', 'steps'}, {'QuestPlan', 'last'}, {'QuestPlan', 'trips'},
    {'QuestPlan', 'journey'}, {'QuestPlan', 'bagRun'}}

S.SLICE_MS = 6           -- work per frame; a pause point is never more than a few ms past the one before
S.stats = {builds = 0, slices = 0, maxSliceMS = 0, lastWallMS = 0, lastSlices = 0, joined = 0, queued = 0, finishedNow = 0}

local job                -- the build under way or waiting for its first slice
local current            -- the coroutine S.Pause may yield (the build, or one S.Pcall runs inside it)
local sliceStart         -- debugprofilestop() when this slice began; nil outside a slice (no pausing)

-- The clock and the next frame; offline replays put their own here and set S.forced.
function S.clock() return debugprofilestop() end
function S.after(fn) C_Timer.After(0, fn) end
local function clock() return S.clock() end
local function pack(...) return {n = select('#', ...), ...} end
local NO_SCOPE = {Enter = function() end, Leave = function() end}

-- The game, a frame timer and a clock: slicing on. Offline (no C_Timer) every build runs at once, as before.
function S.CanSlice()
    if S.forced then return true end
    return type(debugprofilestop) == 'function' and type(C_Timer) == 'table' and type(C_Timer.After) == 'function'
end
-- A build is waiting or under way.
function S.Busy() return job ~= nil end
-- A build has run part-way: what it has written so far is not a plan yet.
function S.Started() return job ~= nil and job.started == true end
-- Running inside the build (its own code may plan and draw as it always did).
function S.Inside()
    return current ~= nil and running() == current
end

-- Where the build may stop for this frame.
-- `always`: stop here whatever is left of the frame's budget.
function S.Pause(always)
    if not sliceStart or running() ~= current then return end
    if S.Audit then S.Audit() end
    if always or clock() - sliceStart >= S.SLICE_MS then yield() end
end

-- pcall, through which S.Pause passes: inside a sliced build `f` runs in a coroutine of its own and each pause inside it
-- pauses the build too. Errors come back exactly as pcall gives them.
function S.Pcall(f, ...)
    if not sliceStart or running() ~= current then return pcall(f, ...) end
    local parent, co = current, create(f)
    current = co
    local values = pack(resume(co, ...))
    while status(co) == 'suspended' do
        current = parent
        yield()
        current = co
        values = pack(resume(co))
    end
    current = parent
    return unpack(values, 1, values.n)
end

local function report(err)
    local handler = type(geterrorhandler) == 'function' and geterrorhandler()
    if handler then handler(err) else error(err, 0) end
end

local step
local function schedule(j)
    if j.scheduled then return end
    j.scheduled = true
    S.after(function() j.scheduled = false if job == j then step() end end)
end
local function newJob(after)
    return {afters = after and {after} or {}}
end
-- What the build does: the plan, then each caller's own follow-up (select the first step, redraw), all in the same
-- snapshot of the game as the plan.
local function body(j)
    local P = ns.ProfessionGuide
    P.Refresh()
    -- The redraw (about 17 ms in the game) always gets a frame of its own (live-audit 39, 65).
    S.Pause(true)
    for _, after in ipairs(j.afters) do after() end
end

-- The plan's own fields: the build's values in for its slice, the old plan's back between slices.
local function holdIn(j)
    j.outside = {}
    for i, f in ipairs(HELD) do
        local m = ns[f[1]]
        if m then
            j.outside[i] = m[f[2]]
            if j.built then m[f[2]] = j.built[i] end
        end
    end
end
local function holdOut(j)
    j.built = {}
    for i, f in ipairs(HELD) do
        local m = ns[f[1]]
        if m then j.built[i] = m[f[2]]; m[f[2]] = j.outside[i] end
    end
end

-- One slice of the build (or the whole rest of it, `now`).
local function run(j, now)
    local E, P = ns.Forever, ns.ProfessionGuide
    if not j.started then
        j.started, j.startMS = true, clock()
        j.thread = create(body)
        j.scope = E and E.SnapshotScope and E.SnapshotScope() or NO_SCOPE
        -- The request that started this build is being served: a dirty flag set from here on asks for one more.
        if P then P.dirty = false end
        S.stats.builds = S.stats.builds + 1
        -- The snapshot of the character (about 20 ms in the game) has this frame; planning begins in the next
        -- (live-audit 65). It counts as the build's first slice. A caller that needs the plan now goes straight on.
        if not now then
            local ms = clock() - j.startMS
            j.slices, j.maxSliceMS = 1, ms
            S.stats.slices = S.stats.slices + 1
            if ms > S.stats.maxSliceMS then S.stats.maxSliceMS = ms end
            return false
        end
    elseif P and P.dirty then
        -- Asked for meanwhile (the road ready, a party bag...): served by one more build once this one swaps in.
        j.again, P.dirty = true, false
    end
    j.scope.Enter()
    holdIn(j)
    current, sliceStart = j.thread, not now and clock() or nil
    local began = clock()
    local ok, err = resume(j.thread, j)
    current, sliceStart = nil, nil
    j.scope.Leave()
    local ms = clock() - began
    -- Part-way, or failed: the old plan holds. Done: the new plan stays (it swaps in whole).
    if not ok or status(j.thread) ~= 'dead' then holdOut(j) end
    j.slices = (j.slices or 0) + 1
    S.stats.slices = S.stats.slices + 1
    if ms > S.stats.maxSliceMS then S.stats.maxSliceMS = ms end
    if ms > (j.maxSliceMS or 0) then j.maxSliceMS = ms end
    if ok and status(j.thread) ~= 'dead' then return false end
    -- Swapped in (or failed): the next build, if one was asked for, starts from the newest state.
    job = j.next
    S.stats.lastWallMS, S.stats.lastSlices, S.stats.lastMaxSliceMS = clock() - j.startMS, j.slices, j.maxSliceMS
    if S.OnDone then S.OnDone(S.stats.lastWallMS, j.slices, j.maxSliceMS) end
    if j.again and P then P.dirty = true end
    -- A redraw held meanwhile: in the next free frame (FrameSlot.lua), merged with any other.
    if j.redraw and ns.NormalUI and ns.NormalUI.Refresh then
        if E and E.RedrawLater then E.RedrawLater() else ns.NormalUI.Refresh() end
    end
    if job then schedule(job) end
    if not ok then report(err) end
    return true
end
-- One frame's slice (the frame timer calls it).
function S.Step()
    local j = job
    if not j then return end
    -- Another heavy piece of GF's work has this frame (FrameSlot.lua, live-audit 65): the slice runs in the next one.
    local slot = ns.FrameSlot
    if slot and not slot.Take('plan-slice') then schedule(j) return end
    if not run(j) then schedule(j) end
end
step = function() S.Step() end

-- Rebuild the plan in slices, then call `after` (optional) in the plan's snapshot once it has swapped in. False when
-- the caller must rebuild at once itself: offline, or already inside the build.
function S.Request(after)
    if not S.CanSlice() or S.Inside() then return false end
    if job and not job.started then
        if after then job.afters[#job.afters + 1] = after end
        S.stats.joined = S.stats.joined + 1
        return true
    end
    if job then
        job.next = job.next or newJob()
        if after then job.next.afters[#job.next.afters + 1] = after end
        S.stats.queued = S.stats.queued + 1
        return true
    end
    job = newJob(after)
    schedule(job)
    return true
end
-- Rebuild the plan: in slices when the game allows, else at once in one snapshot; `after` (optional) follows the plan.
function S.Rebuild(after)
    if S.Request(after) then return end
    local E, P = ns.Forever, ns.ProfessionGuide
    E.WithSnapshot(function() P.Refresh(); if after then after() end end)
end
-- Finish the build under way at once, its follow-ups included (a caller that needs the plan now). A build queued after
-- it stays queued.
function S.Finish()
    local j = job
    if not j or S.Inside() then return end
    S.stats.finishedNow = S.stats.finishedNow + 1
    run(j, true)
end
-- A redraw asked for while the build is part-way: the step list keeps showing the old plan; it is drawn once the new
-- plan has swapped in.
function S.HoldRedraw()
    if job and job.started and not S.Inside() then job.redraw = true return true end
    return false
end

-- ---------------------------------------------------------------- hooks (this file loads last: every planner wrapper
-- is in place)
local E, P, N = ns.Forever, ns.ProfessionGuide, ns.NormalUI
-- The same pause points serve a job FrameSlot.lua runs in slices (the recipe-vendor check, live-audit 65).
if E then
    local slot = ns.FrameSlot
    local framePause = slot and slot.Pause
    E.PlanPause = framePause and function() S.Pause(); framePause() end or S.Pause
end
-- A caller that rebuilds at once (a click, the login plan) finishes the build under way first, so it never plans from
-- a part-way plan. A build not begun yet is that rebuild, run now.
if P and type(P.Refresh) == 'function' then
    local refresh = P.Refresh
    P.Refresh = function(...)
        if job and not S.Inside() then
            local fresh = not job.started
            S.Finish()
            if fresh then return P.steps end
        end
        return refresh(...)
    end
end
-- The step list is not redrawn from a plan part-way: it keeps showing the old one until the new one swaps in.
if N and type(N.Refresh) == 'function' then
    local draw = N.Refresh
    N.Refresh = function(...)
        if S.HoldRedraw() then return end
        return draw(...)
    end
end
