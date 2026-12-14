-- The game's profession window (skillup-chance ticket 02): each recipe row shows its skill-up chance in the game's
-- difficulty color, and a "Sort by" section at the bottom of the game's own Filter menu orders the list by skill-up
-- chance, cheapest skill point or craft profit. A GF sort shows one flat list; Default gives the game's list back.
-- The chance sort goes by colour (orange to gray), then the percent shown; among the same shown percent, recipes the
-- bags allow crafting now come first (skillup-chance 04).
-- GF adds nothing while SkillUp Forever is loaded (it has its own sort), with the gamepad interface on, in a linked or
-- guild window, or when the player turns it off in GF's settings.
--
-- Taint care, from how this client's profession window behaves: GF never selects a recipe, never calls the page's
-- Init, and writes no fields onto the game's rows (row text is kept in a weak table keyed by row). A sorted list is a
-- new data provider holding the game's own row data, so a click on a row is still the game's own click.
local _, ns = ...
local E = ns.Forever
local W = {}
ns.ProfessionWindow = W

W.Modes = {{'default', 'Default'}, {'chance', 'Skill-up chance'}, {'cost', 'Cheapest skill-up'}, {'profit', 'Highest profit'}}
local VALID = {}
for _, mode in ipairs(W.Modes) do VALID[mode[1]] = true end

local function db() return E and type(E.db) == 'table' and E.db or nil end
local function progression() return ns.ProfessionProgression end
local function call(fn, ...)
    if type(fn) ~= 'function' then return end
    if E and E.Call then return E.Call(fn, ...) end
    local ok, a, b, c, d = pcall(fn, ...)
    if ok then return a, b, c, d end
end

local function skillUpLoaded()
    if _G.SkillUpForever ~= nil then return true end
    local loaded = C_AddOns and C_AddOns.IsAddOnLoaded or _G.IsAddOnLoaded
    return call(loaded, 'SkillUpForever') == true
end
local function gamepad()
    return InputUtil and type(InputUtil.IsGamepadUIEnabled) == 'function' and call(InputUtil.IsGamepadUIEnabled) == true
end

function W.Enabled()
    local d = db()
    return d ~= nil and not d.professionWindowOff and not skillUpLoaded()
end
function W.Mode()
    local d = db()
    local mode = d and d.professionSort
    return VALID[mode] and mode or 'default'
end

-- ---------------------------------------------------------------- the open profession, read live
local professionNames
local function canonical(id, name)
    if not professionNames then
        professionNames = {}
        for n, i in pairs(ns.ForeverFacts and ns.ForeverFacts.professionIDs or {}) do professionNames[i] = n end
    end
    return professionNames[id] or name
end
-- A one-profession character state from the open window, so the chance follows each skill-up at once.
local function liveState()
    local book = C_TradeSkillUI and call(C_TradeSkillUI.GetBaseProfessionInfo)
    if type(book) ~= 'table' or type(book.skillLevel) ~= 'number' or book.skillLevel < 1 then return end
    local name = canonical(book.professionID, book.professionName or book.displayName)
    if type(name) ~= 'string' then return end
    local state = {skills = {[name] = {rank = book.skillLevel, cap = book.maxSkillLevel}}, professionRanks = {}}
    if E and type(E.state) == 'table' then state.inventory, state.faction = E.state.inventory, E.state.faction end
    return state, name
end
W.LiveState = liveState

local function recipeFor(info, profession)
    return {spellID = info.recipeID, profession = profession, known = info.learned == true, name = info.name}
end

-- Can the player craft it now: the game's own count of crafts the bags allow. The game's live answer first, so a
-- bag change counts before the game rebuilds its rows; the row's copy otherwise.
local function readable(v) return not (E and E.Public) or E.Public(v) end
local function craftable(info)
    local live = C_TradeSkillUI and call(C_TradeSkillUI.GetRecipeInfo, info.recipeID)
    local count = type(live) == 'table' and readable(live) and live.numAvailable
    if type(count) ~= 'number' or not readable(count) then count = info.numAvailable end
    return type(count) == 'number' and readable(count) and count > 0
end

-- ---------------------------------------------------------------- the sorted list
-- Recipes in the game's provider, depth first, once each (the Favorites copy is skipped).
local function collect(node, out, seen)
    for _, child in ipairs(node:GetNodes()) do
        local data = child:GetData()
        local info = type(data) == 'table' and data.recipeInfo
        if type(info) == 'table' and info.recipeID and not info.favoritesInstance and not seen[info.recipeID] then
            seen[info.recipeID] = true
            out[#out + 1] = data
        end
        collect(child, out, seen)
    end
end

-- A flat provider in the chosen order, or nil for Default.
function W.BuildSorted(source, mode)
    local P = progression()
    if mode == 'default' or not P or not source or not source.GetRootNode then return end
    local state, profession = liveState()
    if not state then return end
    local rows = {}
    collect(source:GetRootNode(), rows, {})
    local entries = {}
    for _, data in ipairs(rows) do
        local info = data.recipeInfo
        entries[#entries + 1] = {name = info.name, data = data, craftable = mode == 'chance' and craftable(info),
            values = P.SortValues(recipeFor(info, profession), state)}
    end
    P.SortEntries(entries, mode)
    local sorted = CreateTreeDataProvider()
    for _, entry in ipairs(entries) do sorted:Insert(entry.data) end
    return sorted
end

local recipeList
local replacing, nativeProvider = false, nil
local builtProviders = setmetatable({}, {__mode = 'k'})
local warned = false

local function rowKeys(provider)
    local keys = {}
    local function walk(node)
        for _, child in ipairs(node:GetNodes()) do
            local data = child:GetData()
            local info = type(data) == 'table' and data.recipeInfo
            keys[#keys + 1] = info and tostring(info.recipeID) or '-'
            walk(child)
        end
    end
    walk(provider:GetRootNode())
    return table.concat(keys, ',')
end

local function setProvider(scrollBox, provider)
    replacing = true
    pcall(scrollBox.SetDataProvider, scrollBox, provider, ScrollBoxConstants and ScrollBoxConstants.RetainScrollPosition)
    replacing = false
end

local function applyList(scrollBox)
    if replacing or not scrollBox then return end
    local source = scrollBox.GetDataProvider and scrollBox:GetDataProvider()
    if not (source and source.GetRootNode) then return end
    if not builtProviders[source] then nativeProvider = source end
    local base = builtProviders[source] and nativeProvider or source
    local linked = C_TradeSkillUI and (call(C_TradeSkillUI.IsTradeSkillLinked) or call(C_TradeSkillUI.IsTradeSkillGuild))
    local built
    if W.Enabled() and not linked and not gamepad() then
        local ok, result = pcall(W.BuildSorted, base, W.Mode())
        if ok then built = result
        elseif not warned then
            warned = true
            if ns.Print then ns.Print('Profession window sorting failed and is off for now: ' .. tostring(result)) end
        end
    end
    if not built then
        if builtProviders[source] and nativeProvider then setProvider(scrollBox, nativeProvider) end
        return
    end
    -- Rebuilding the list already shown would clear the game's row selection: keep it.
    if builtProviders[source] and rowKeys(source) == rowKeys(built) then return end
    builtProviders[built] = true
    setProvider(scrollBox, built)
end

-- ---------------------------------------------------------------- row text
local rowTexts = setmetatable({}, {__mode = 'k'})
local function color(hex)
    local r, g, b = tonumber(hex:sub(1, 2), 16), tonumber(hex:sub(3, 4), 16), tonumber(hex:sub(5, 6), 16)
    return (r or 255) / 255, (g or 255) / 255, (b or 255) / 255
end

local function decorate(row, elementData, state, profession)
    local text = rowTexts[row]
    local data = elementData and elementData.GetData and elementData:GetData()
    local info = type(data) == 'table' and data.recipeInfo
    local P = progression()
    local standing
    if W.Enabled() and not gamepad() and P and type(info) == 'table' and info.recipeID then
        if not state then state, profession = liveState() end
        if state then standing = P.Standing(recipeFor(info, profession), state) end
    end
    if not standing or standing.kind == 'red' then
        if text then text:Hide() end
        return
    end
    if not text then
        text = row:CreateFontString(nil, 'OVERLAY', 'GameFontHighlightSmall')
        text:SetJustifyH('RIGHT')
        text:SetPoint('RIGHT', row, 'RIGHT', -6, 0)
        rowTexts[row] = text
    end
    text:SetText(P.ShownPercent(standing.chance or 0) .. '%')
    text:SetTextColor(color(P.DifficultyColors[standing.kind] or 'ffffff'))
    text:Show()
    -- Keep a long recipe name from running under the percent.
    local label = row.Label
    if label and label.GetWidth then
        local count = row.Count and row.Count:IsShown() and row.Count:GetStringWidth() or 0
        local available = row:GetWidth() - text:GetUnboundedStringWidth() - count - 30
        if label:GetWidth() > available then label:SetWidth(math.max(available, 40)) end
    end
end

local function redecorate()
    if not (recipeList and recipeList.ScrollBox and recipeList.ScrollBox.ForEachFrame) then return end
    local state, profession = liveState()
    recipeList.ScrollBox:ForEachFrame(function(row, elementData)
        pcall(decorate, row, elementData, state, profession)
    end)
end

local function refresh()
    if recipeList and recipeList:IsVisible() then
        applyList(recipeList.ScrollBox)
        redecorate()
    end
end
W.Refresh = refresh

function W.SetMode(mode)
    local d = db()
    if not d or not VALID[mode] then return end
    d.professionSort = mode ~= 'default' and mode or nil
    refresh()
end
function W.SetEnabled(on)
    local d = db()
    if not d then return end
    d.professionWindowOff = not on or nil
    W.SyncMenu()
    refresh()
end

-- ---------------------------------------------------------------- the Filter menu
local filterMenu
local function addSortSection(owner, root)
    if not recipeList or owner ~= recipeList.FilterDropdown or not W.Enabled() then return end
    root:CreateDivider()
    root:CreateTitle('Sort by')
    for _, option in ipairs(W.Modes) do
        root:CreateRadio(option[2], function(mode) return W.Mode() == mode end, function(mode)
            W.SetMode(mode)
            return MenuResponse and MenuResponse.Refresh
        end, option[1])
    end
end
-- The menu change is withdrawn while it should not show: with the gamepad interface on, addon code inside the
-- game's own menu taints the gamepad focus.
function W.SyncMenu()
    if not (Menu and type(Menu.ModifyMenu) == 'function') then return end
    local wanted = recipeList ~= nil and W.Enabled() and not gamepad()
    if not wanted and filterMenu then
        pcall(filterMenu.Unregister, filterMenu)
        filterMenu = nil
    elseif wanted and not filterMenu then
        filterMenu = Menu.ModifyMenu('MENU_PROFESSIONS_FILTER', addSortSection)
    end
end

-- ---------------------------------------------------------------- attaching to the game's window
local function attach()
    if recipeList or skillUpLoaded() then return end
    local page = ProfessionsFrame and ProfessionsFrame.CraftingPage
    local list = page and page.RecipeList
    if not (list and list.ScrollBox and ScrollUtil and type(CreateTreeDataProvider) == 'function') then return end
    recipeList = list
    ScrollUtil.AddInitializedFrameCallback(list.ScrollBox, function(_, row, elementData)
        pcall(decorate, row, elementData)
    end, W)
    -- The game calls a callback with its owner (W here), not the scroll box: read the scroll box from the list, so
    -- every list the game sets is re-sorted at once. Taking the first argument as the scroll box left the game's own
    -- order up until a later event re-sorted it, so the window swapped between the two (live-audit 22).
    list.ScrollBox:RegisterCallback('OnDataProviderReassigned', function() applyList(list.ScrollBox) end, W)
    W.SyncMenu()
end

local events = type(CreateFrame) == 'function' and CreateFrame('Frame')
if events then
    events:RegisterEvent('ADDON_LOADED')
    events:RegisterEvent('PLAYER_LOGIN')
    for _, event in ipairs({'SKILL_LINES_CHANGED', 'TRADE_SKILL_LIST_UPDATE', 'BAG_UPDATE_DELAYED',
        'INPUT_DEVICE_INTERFACE_TRANSITION'}) do
        pcall(events.RegisterEvent, events, event)
    end
    events:SetScript('OnEvent', function(_, event, name)
        if event == 'ADDON_LOADED' and name == 'Blizzard_Professions' or event == 'PLAYER_LOGIN' then
            attach()
        elseif recipeList then
            if event == 'INPUT_DEVICE_INTERFACE_TRANSITION' then W.SyncMenu() end
            -- Crafting and bag changes fire in bursts: re-sort once after the burst.
            if W.pending then return end
            if C_Timer and C_Timer.After then
                W.pending = true
                C_Timer.After(0.3, function() W.pending = nil; refresh() end)
            else refresh() end
        end
    end)
end
