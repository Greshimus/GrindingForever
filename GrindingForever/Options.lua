-- Options > AddOns > Grinding Forever: every GF setting on one page of the game's own settings list, so nothing needs a
-- slash command (owner, 2026-12-01). Each row reads and writes GF's own saved choice through a proxy, so GF's panel and
-- this page always agree. Rows go in through Settings.RegisterInitializer from secure delegates, the way other Forever
-- addons build their pages: rows inserted straight from addon code taint the settings search in this client. The page
-- opens through C_SettingsUtil.OpenSettingsPanel by secure call (the client refuses Settings.OpenToCategory to addons).
local _, ns = ...
local E = ns.Forever
local Settings = _G.Settings
if not (E and type(Settings) == 'table' and type(Settings.RegisterVerticalLayoutCategory) == 'function'
    and type(Settings.RegisterProxySetting) == 'function' and type(Settings.RegisterInitializer) == 'function') then return end

local O = {}
ns.Options = O
local TITLE, PREFIX = 'Grinding Forever', 'GrindingForever_'
local TYPES = Settings.VarType or {}
local BOOL, TEXT, NUMBER = TYPES.Boolean or 'boolean', TYPES.String or 'string', TYPES.Number or 'number'
local HOOK_TRIES, HOOK_WAIT = 30, 2       -- GF's Settings button: tries to find it, seconds apart
local category, extras = nil, {}

local delegates = {}
local function secure(fn)
    local make = _G.CreateSecureDelegate
    if type(make) ~= 'function' or type(fn) ~= 'function' then return fn end
    local delegate = delegates[fn]
    if not delegate then delegate = make(fn); delegates[fn] = delegate end
    return delegate
end
local function closure(fn, ...)
    local make = _G.GenerateClosure
    if type(make) == 'function' then return secure(make)(fn, ...) end
    local args = {...}
    return function(...) return fn(unpack(args), ...) end
end
local function db() return type(E.db) == 'table' and E.db or nil end
local function add(initializer) if initializer then Settings.RegisterInitializer(category, initializer) end end
local function proxy(key, kind, name, default, get, set)
    return Settings.RegisterProxySetting(category, PREFIX .. key, kind, name, default, get, set)
end

-- ---------------------------------------------------------------- rows (the owner's build adds its own through O.Extend)
function O.Section(name, tooltip)
    local make = _G.CreateSettingsListSectionHeaderInitializer
    if type(make) == 'function' then add(secure(make)(name, tooltip)) end
end
function O.Checkbox(key, name, tooltip, get, set)
    local setting = proxy(key, BOOL, name, false, function() return get() == true end, function(value) set(value == true) end)
    add(secure(Settings.CreateCheckboxInitializer)(setting, nil, tooltip))
end
-- options: {value, label} pairs in menu order.
function O.Choice(key, name, tooltip, options, get, set)
    local setting = proxy(key, TEXT, name, options[1][1], get, set)
    local container = secure(Settings.CreateControlTextContainer)()
    for _, option in ipairs(options) do secure(container.Add)(container, option[1], option[2]) end
    add(secure(Settings.CreateDropdownInitializer)(setting, closure(container.GetData, container), tooltip))
end
local function percent(value) return value .. '%' end
function O.Slider(key, name, tooltip, minimum, maximum, step, get, set)
    local setting = proxy(key, NUMBER, name, maximum, get, set)
    local options = secure(Settings.CreateSliderOptions)(minimum, maximum, step)
    local slider = _G.MinimalSliderWithSteppersMixin
    if type(options.SetLabelFormatter) == 'function' and slider and slider.Label and type(securecallfunction) == 'function' then
        secure(options.SetLabelFormatter)(options, slider.Label.Right, closure(securecallfunction, percent))
    end
    add(secure(Settings.CreateSliderInitializer)(setting, options, tooltip))
end
function O.Button(name, label, tooltip, click)
    local make = _G.CreateSettingsButtonInitializer
    if type(make) == 'function' then add(secure(make)(name, label, click, tooltip, false)) end
end
-- More rows at the end of the page.
function O.Extend(fn) if category then fn(O) else extras[#extras + 1] = fn end end
-- Open the page (not in combat, where the game refuses it).
function O.Open()
    if not category or (InCombatLockdown and InCombatLockdown()) then return false end
    local open = C_SettingsUtil and C_SettingsUtil.OpenSettingsPanel
    if type(open) == 'function' and type(securecallfunction) == 'function' then
        securecallfunction(open, category:GetID())
        return true
    end
    return pcall(Settings.OpenToCategory, category:GetID()) and true or false
end

-- ---------------------------------------------------------------- GF's settings
-- GF's pieces, looked up when used: they load in order and some build their windows later.
local function plan() return ns.QuestPlan end
local function questMap() return ns.QuestMap end
local function planner() return ns.ForeverQuestPlanner end
local function window() return ns.NormalUI end
local function nodes() return ns.MapControls99 end
local function call(fn, ...) if type(fn) == 'function' then return fn(...) end end

-- A choice saved on GF's character data that also redraws GF's list and moves the matching switch on GF's panel.
local function panelChoice(key, switch)
    return function(value)
        local d = db()
        if not d then return end
        d[key] = value
        local N = window()
        local root = N and N.root
        if root and root[switch] and root[switch].Select then root[switch]:Select(value) end
        if N and N.Resync then N.rowStart = 1; pcall(N.Resync) end
    end
end
local function saved(key, value) return function() local d = db() return d and d[key] == value end end
local function flag(key) return function() local d = db() return d and d[key] == true end, function(on) local d = db() if d then d[key] = on end end end
local AUTOMATIC = {
    {'autoFlights', 'Automatically take guide flights', 'When a guide step says to fly, GF picks the flight at the flight master for you.'},
    {'autoAcceptQuests', 'Automatically accept quests', 'GF accepts the quests its steps ask for when you talk to the quest giver.'},
    {'autoTurnInQuests', 'Automatically turn in quests', 'GF hands in finished quests when you talk to the quest giver (you still pick a reward when there is a choice).'},
}
-- Quest map rows: key, label, help, and whether the saved value means "off".
local MAP = {
    {'off', 'Quest markers on the world map', 'Quests you can pick up (!), hand-ins (?), objective spots and patrol routes on the world map.', true},
    {'gray', 'Show too-low (gray) quests', 'Also mark quests that are too low to be worth your time.', false},
    {'minimapObjectivesOff', 'Objective spots on the minimap', 'Nearby objective spots on the minimap: claw marks for creatures to kill, a hand for things to loot or use.', true},
    {'patrolsOff', 'Patrol paths', 'The paths of named mobs your quests need, as lines on the world map and a dotted trail on the minimap.', true},
}
local CONTINENT = {['Eastern Kingdoms'] = 'ek', Kalimdor = 'kalimdor'}
local function farmingRoute()
    local F = ns.FarmingPlanner
    if not F then return end
    if F.route then F.Stop('Quest guide resumed.') return end
    local ok, why = F.StartCurrent()
    if not ok and why and ns.Print then ns.Print(why) end
end
local function reload() if C_UI and C_UI.Reload then C_UI.Reload() elseif ReloadUI then ReloadUI() end end
-- Holidays (holiday rings ticket 04): one box per Holiday, saved on the character as holidays[name] = true. All start
-- off. The step list reads them once Holiday rings ship.
local function holidayBox(name)
    return function() local d = db() return d ~= nil and type(d.holidays) == 'table' and d.holidays[name] == true end,
        function(on)
            local d = db()
            if not d then return end
            if type(d.holidays) ~= 'table' then d.holidays = {} end
            d.holidays[name] = on or nil
        end
end

local function build()
    category = Settings.RegisterVerticalLayoutCategory(TITLE)

    O.Section('Guide')
    O.Choice('journey', 'Journey', 'Leveling: the quests and steps that level you fastest. Completionist: every quest, in GF\'s own world-wide order.',
        {{'Leveling', 'Leveling'}, {'Completionist', 'Completionist'}},
        function() return saved('journey', 'Completionist')() and 'Completionist' or 'Leveling' end, panelChoice('journey', 'journeySwitch'))
    O.Choice('pace', 'Pace', 'Grinding: as fast as possible. Relaxed: gentler steps, with more time for fishing and gathering.',
        {{'Grinding', 'Grinding'}, {'Relaxed', 'Relaxed'}},
        function() return saved('pace', 'Relaxed')() and 'Relaxed' or 'Grinding' end, panelChoice('pace', 'paceSwitch'))
    for _, row in ipairs(AUTOMATIC) do O.Checkbox(row[1], row[2], row[3], flag(row[1])) end
    O.Checkbox('planAhead', 'Plan ahead', 'GF puts your quests into trips and adds errands, gold, profession and dungeon steps on the way.',
        function() return not saved('questPlanOff', true)() end, function(on) call(plan() and plan().SetPlanEnabled, on) end)
    O.Checkbox('planWatch', 'Track the plan\'s quests in the objective tracker', 'GF adds the current trip\'s quests to the game\'s objective tracker.',
        function() return not saved('planWatchOff', true)() end, function(on) call(plan() and plan().SetWatch, on) end)
    O.Choice('continent', 'Quest continent', 'Automatic lets GF choose; otherwise GF keeps its quests on one continent.',
        {{'auto', 'Automatic'}, {'ek', 'Eastern Kingdoms'}, {'kalimdor', 'Kalimdor'}},
        function() local Q = planner() return CONTINENT[Q and call(Q.PreferredContinent) or ''] or 'auto' end,
        function(value) local Q = planner() call(Q and Q.SetContinentPreference, value) end)

    O.Section('Holidays')
    local holidays = ns.HolidayQuestData and ns.HolidayQuestData.order or {}
    for _, name in ipairs(holidays) do
        O.Checkbox('holiday_' .. name:gsub('%W', ''), name,
            'While ' .. name .. ' is on, GF takes you round its quests from your next Hub, then back to where you left off.',
            holidayBox(name))
    end

    O.Section('Quest map')
    for _, row in ipairs(MAP) do
        local key, inverted = row[1], row[4]
        O.Checkbox('map_' .. key, row[2], row[3],
            function() local M = questMap() return M ~= nil and M.Option(key) ~= inverted end,
            function(on) local M = questMap() if M then M.SetOption(key, on ~= inverted) end end)
    end

    O.Section('World map nodes')
    O.Checkbox('worldNodes', 'Gathering nodes on the world map', 'GF\'s herb, ore and fishing spots on the world map.',
        function() local V = nodes() return V ~= nil and call(V.Mode) == 'World Map' end,
        function(on) local V = nodes() call(V and V.SetMode, on and 'World Map' or 'Off') end)

    O.Section('Gathering on the way')
    for _, row in ipairs({{'Herbalism', 'Herbs on the way'}, {'Mining', 'Ore on the way'}}) do
        local kind = row[1]
        O.Checkbox('wayside' .. kind, row[2],
            'On a zone ring, GF names a ' .. (kind == 'Herbalism' and 'herb' or 'mining node') .. ' you can gather near your way under the current step and pins it on the map. Never changes the ring.',
            function() local W = ns.WaysideNodes return W ~= nil and W.Enabled(kind) end,
            function(on) local W = ns.WaysideNodes call(W and W.SetEnabled, kind, on) end)
    end
    O.Checkbox('nodeGlow', 'Glow on nodes and bodies you can gather or skin',
        'A glowing spell effect on the herb, ore or fishing pool your character can gather right now, or the body it can skin, at the game\'s interact marker.',
        function() local K = ns.NavigationCompass return K == nil or K.GlowEnabled == nil or K.GlowEnabled() end,
        function(on) local K = ns.NavigationCompass call(K and K.SetGlow, on) end)

    O.Section('Professions')
    O.Checkbox('professionWindow', 'Skill-up chance and sorting in the profession window',
        'GF shows each recipe\'s skill-up chance in the game\'s profession window and adds "Sort by" to its Filter menu. Off while SkillUp Forever is loaded.',
        function() return not saved('professionWindowOff', true)() end,
        function(on) local W = ns.ProfessionWindow if W then W.SetEnabled(on) else local d = db() if d then d.professionWindowOff = not on or nil end end end)

    O.Section('Appearance')
    O.Choice('look', 'Look', 'The style of GF\'s windows. A new look shows after the interface reloads.',
        {{'forever', 'Forever'}, {'natural', 'Natural'}},
        function() local S = ns.UIStyle return S and call(S.ReadLook, db()) or 'natural' end,
        function(value) local S = ns.UIStyle call(S and S.SaveLook, db(), value) end)
    O.Button('Reload the interface', 'Reload', 'Shows a new look now.', reload)
    O.Slider('backgroundOpacity', 'Background opacity', 'How solid the woodgrain and parchment behind GF\'s windows are.', 0, 100, 5,
        function() local N = window() return N and call(N.BackgroundOpacity) or 100 end,
        function(value) local N = window() call(N and N.SetBackgroundOpacity, value) end)

    O.Section('Windows and reports')
    O.Button('Open the guide', 'Open', 'Shows GF\'s guide window.', function() call(ns.UI and ns.UI.Show) end)
    O.Button('Recover GF windows', 'Recover', 'Brings GF\'s windows back on screen if one went missing.', function() local N = window() call(N and N.RecoverPanels) end)
    O.Button('Farming route', 'Start / stop', 'Plans a farming route for the current step, or stops it and goes back to quests.', farmingRoute)
    O.Button('Show the plan', 'Show', 'Opens GF\'s plan as a page in GF\'s window: trips, errands, gold, professions and dungeons. Close this settings window to read it.', function() call(plan() and plan().Report) end)
    O.Button('Show the road to 60', 'Show', 'Opens the road to 60 as a page in GF\'s window: zones, training and gold. Close this settings window to read it.', function() call(plan() and plan().RoadReport) end)

    for _, fn in ipairs(extras) do pcall(fn, O) end
    extras = {}
    Settings.RegisterAddOnCategory(category)
end

-- GF's own Settings button opens this page; its small window stays as the fallback (in combat, or without the page).
local function hookSettingsButton()
    local N = window()
    local button = N and N.root and N.root.settings
    if not button then return false end
    if button.gfOptionsPage then return true end
    local original = button:GetScript('OnClick')
    button:SetScript('OnClick', function(self, ...)
        if not O.Open() and original then original(self, ...) end
    end)
    button.gfOptionsPage = true
    return true
end

local events = CreateFrame('Frame')
events:RegisterEvent('PLAYER_LOGIN')
events:SetScript('OnEvent', function(self)
    self:UnregisterAllEvents()
    local ok, err = pcall(build)
    if not ok then O.lastError = tostring(err) end
    local tries = 0
    local function hook()
        tries = tries + 1
        if not hookSettingsButton() and tries < HOOK_TRIES and C_Timer and C_Timer.After then C_Timer.After(HOOK_WAIT, hook) end
    end
    hook()
end)
