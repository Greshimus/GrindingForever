-- The Farming tab's Writs section (repeatables ticket 09): the Craftsman's Writs GF has seen on the Auction House, in
-- GF's own saved prices, cheapest reputation first. A row costs the writ's price plus the crafted items it asks for, or
-- just the writ when the character can craft them ("you can craft this"). The player chooses and buys; GF never buys.
-- Writs stay off rings and keep their batch hand-in (Barrens, Redridge).
-- Blizzard's hotfix of 2026-12-08 (Wowhead Forever news, read 2026-12-09): each writ is one-time per character
-- (was daily); Journeyman +175, Expert +225 from level 20, Artisan +300 from level 35. Writs this character has done
-- are left out and counted; while *Special Deliveries* is not done, its next 3 writs also count toward it (+4,000).
-- The writs are read from the quest catalog (QuestData: "Craftsman's Writ: ..." quests, their writ item and the
-- crafted item asked for); the tier comes from the pre-hotfix amount in QuestRewardData (75, 125 or 200).
-- Pure planning first (no game calls); W.LiveState at the end reads the game through Main.lua's market state.
local _, ns = ...
local W = {}
ns.Writs = W

local floor, max, huge, format, sort = math.floor, math.max, math.huge, string.format, table.sort
local NONE = {}
W.OLD_DAYS = 14
-- Tier by the catalog's pre-hotfix amount: name, new amount, lowest level.
W.TIERS = {
    [75] = {name = 'Journeyman', rep = 175, level = 1},
    [125] = {name = 'Expert', rep = 225, level = 20},
    [200] = {name = 'Artisan', rep = 300, level = 35},
}
W.FACTIONS = {Horde = 2587, Alliance = 2586}
W.FACTION_NAMES = {[2587] = 'Durotar Supply and Logistics', [2586] = 'Azeroth Commerce Authority'}
local SIDE = {Alliance = 1, Horde = 2}
-- *Special Deliveries* (after *You're Hired!*): 3 completed writs for +4,000. Not in the catalog snapshot yet, and its
-- IDs are unconfirmed: Wowhead Forever's search lists 100362 and 100363 (2026-12-09) but their quest pages were not
-- published. So GF goes by the title: the quest in the log by that name, or a candidate ID only once the game client
-- gives it that title. Unknown either way: no line.
W.SPECIAL_TITLE = 'Special Deliveries'
W.SPECIAL_CANDIDATES = {100362, 100363}
W.SPECIAL_REP, W.SPECIAL_WRITS = '4,000', 3

local function num(v) if type(v) == 'number' and v == v and v > -huge and v < huge then return v end end
-- A writ this side can take: faction-neutral, or the side's own (side: 1 Alliance, 2 Horde).
local function onSide(w, side) return w.side == 0 or w.side == side end

-- ---------------------------------------------------------------- the writs in the catalog
local writs
-- Every writ: {quest, title, writ = writ item, item = crafted item, count, side, tier}.
function W.All()
    if writs then return writs end
    local list = {}
    local quests = ns.ForeverQuestData and ns.ForeverQuestData.quests or NONE
    local rewards = ns.QuestRewardData and ns.QuestRewardData.quests or NONE
    for id, q in pairs(quests) do
        local name = type(q) == 'table' and type(q.title) == 'string' and q.title:match("^Craftsman's Writ: (.+)$")
        local start = name and q.starts and q.starts[1]
        local writ = start and start.kind == 'item' and num(start.id)
        local item, count
        for _, o in ipairs(writ and q.objectives or NONE) do
            if o.kind == 'item' and num(o.target) and o.target ~= writ then item, count = o.target, num(o.count) or 1 end
        end
        local r = rewards[id] and rewards[id].r or NONE
        local tier
        for i = 2, #r, 2 do tier = tier or W.TIERS[r[i]] end
        if item and tier then
            list[#list + 1] = {quest = id, title = name, writ = writ, item = item, count = count, side = num(q.side) or 0, tier = tier}
        end
    end
    sort(list, function(a, b) return a.quest < b.quest end)
    writs = list
    return list
end
-- What GF's own price scan searches for the writs (crafting-plan 17): the writ items this character can still hand in
-- (not done, its faction's), and follow = {[writ item] = crafted item}, searched only after that writ turns out to
-- be listed. A writ whose crafted item the character makes has no follow-up: the section prices it by the writ alone.
-- state as W.Section's; nil (no character known) gives every writ, each with its crafted item to follow.
function W.ScanItems(state)
    local side = state and SIDE[state.faction]
    local done = state and state.done or function() return false end
    local CM = ns.CraftingMarket
    local makes = state and CM and CM.Producers and CM.Producers(state) or NONE
    local items, follow = {}, {}
    for _, w in ipairs(W.All()) do
        if (not side or onSide(w, side)) and not done(w.quest) then
            items[#items + 1] = w.writ
            if makes[w.item] == nil then follow[w.writ] = w.item end
        end
    end
    return items, follow
end

-- ---------------------------------------------------------------- prices
-- An item's saved price and its age in days (nil when unknown). state.auction(item) returns price, age in days.
local function price(state, item)
    local a = state.auction
    if type(a) ~= 'function' then return nil end
    local p, age = a(item)
    p = num(p)
    if not p or p <= 0 then return nil end
    return p, num(age)
end
local function coin(copper)
    local CM = ns.CraftingMarket
    if CM and CM.Coin then return CM.Coin(copper) end
    return floor(copper + 0.5) .. 'c'
end

-- ---------------------------------------------------------------- the section
-- state: level, faction ('Horde'/'Alliance'), auction (function(item) -> copper, age in days), done(quest) -> true
-- when this character has completed it, name(item) -> text, and what CraftingMarket.Producers reads (skills,
-- recipes). Returns {title, faction, rows = {...}, done = n, message, special, old}; rows cheapest reputation first.
function W.Section(state)
    state = state or NONE
    local factionID = W.FACTIONS[state.faction]
    local side = SIDE[state.faction]
    local level = num(state.level) or 1
    local name = state.name or function(id) return 'Item ' .. id end
    local done = state.done or function() return false end
    local CM = ns.CraftingMarket
    local makes = CM and CM.Producers and CM.Producers(state) or NONE
    local out = {title = 'Writs', faction = factionID and W.FACTION_NAMES[factionID], rows = {}, done = 0}
    local unpriced, oldest = 0, nil
    for _, w in ipairs(W.All()) do
        if side and onSide(w, side) then
            if done(w.quest) then out.done = out.done + 1
            elseif level >= w.tier.level then
                local writCost, writAge = price(state, w.writ)
                local craft = makes[w.item] ~= nil
                local itemCost, itemAge
                if not craft then
                    local p
                    p, itemAge = price(state, w.item)
                    itemCost = p and p * w.count
                end
                if writCost and (craft or itemCost) then
                    local age = max(writAge or 0, itemAge or 0)
                    if age > W.OLD_DAYS and (not oldest or age > oldest) then oldest = age end
                    local cost = writCost + (itemCost or 0)
                    local items = (w.count > 1 and (w.count .. ' ') or '') .. name(w.item)
                    local lines = {format('%s writ, +%d reputation.', w.tier.name, w.tier.rep)}
                    if craft then lines[#lines + 1] = format('Writ %s; you can craft this (%s).', coin(writCost), items)
                    else lines[#lines + 1] = format('Writ %s + %s %s.', coin(writCost), items, coin(itemCost)) end
                    if age > W.OLD_DAYS then lines[#lines + 1] = format('Price seen %d days ago.', floor(age)) end
                    out.rows[#out.rows + 1] = {quest = w.quest, writ = w.writ, item = w.item, count = w.count,
                        title = w.title, tier = w.tier.name, rep = w.tier.rep, cost = cost, perRep = cost / w.tier.rep,
                        craft = craft, old = age > W.OLD_DAYS, price = coin(cost), lines = lines}
                elseif writCost then unpriced = unpriced + 1 end
            end
        end
    end
    sort(out.rows, function(a, b)
        if a.perRep ~= b.perRep then return a.perRep < b.perRep end
        return a.quest < b.quest
    end)
    if #out.rows == 0 then
        out.message = unpriced > 0
            and 'Visit the Auction House: GF has seen writs there but not the crafted items they ask for.'
            or 'Visit the Auction House: GF has not seen any writs for sale yet. "Scan profession prices" there checks them.'
    end
    if oldest then out.old = format('Some prices are %d days old; visit the Auction House to refresh them.', floor(oldest)) end
    if #out.rows > 0 and unpriced > 0 then
        out.unpriced = format('%d more %s seen without a price for the crafted items; visit the Auction House.',
            unpriced, unpriced == 1 and 'writ' or 'writs')
    end
    -- Writs done since the hotfix count toward Special Deliveries retroactively; writs done as dailies before it
    -- were not flagged completed, so the done count is the hotfix-era count.
    if state.specialDone == false then
        local left = W.SPECIAL_WRITS - out.done
        out.special = left > 0
            and format('The next %d %s you hand in also count toward Special Deliveries (+%s reputation).',
                left, left == 1 and 'writ' or 'writs', W.SPECIAL_REP)
            or format('Your writs done already count: hand in Special Deliveries (+%s reputation).', W.SPECIAL_REP)
    end
    if out.done > 0 then
        out.doneText = format('%d %s already done on this character (each writ is once only).', out.done, out.done == 1 and 'writ' or 'writs')
    end
    return out
end

-- The card's text: a title and the body lines, best first. `limit` rows at most (default 5).
function W.Lines(section, limit)
    limit = limit or 5
    local lines = {}
    if section.special then lines[#lines + 1] = section.special end
    for i, row in ipairs(section.rows) do
        if i > limit then lines[#lines + 1] = format('(+%d more)', #section.rows - limit); break end
        lines[#lines + 1] = format('%s: %s for +%d (%s)', row.title, row.price, row.rep, row.craft and 'you can craft this' or row.tier)
        if row.old then lines[#lines] = lines[#lines] .. ', old price' end
    end
    if section.message then lines[#lines + 1] = section.message end
    if section.unpriced then lines[#lines + 1] = section.unpriced end
    if section.old then lines[#lines + 1] = section.old end
    if section.doneText then lines[#lines + 1] = section.doneText end
    lines[#lines + 1] = 'You choose and buy; writs are handed in as a batch (Barrens, Redridge).'
    return lines
end

-- ---------------------------------------------------------------- the live game
local CRAFTING = {Alchemy = true, Blacksmithing = true, Enchanting = true, Engineering = true, Leatherworking = true,
    Tailoring = true, Cooking = true, ['First Aid'] = true}
function W.IsCrafter(state)
    for profession in pairs(state and state.skills or NONE) do if CRAFTING[profession] then return true end end
    return false
end
-- The section's state from the game: Main.lua's market state (level, skills, recipes, saved prices with their age),
-- plus faction, completed quests and Special Deliveries.
function W.LiveState()
    local hooks = ns.CraftingMarketHooks
    if not hooks or not hooks.State then return nil end
    local ok, state = pcall(hooks.State)
    if not ok or type(state) ~= 'table' then return nil end
    local E = ns.Forever
    local okF, faction = pcall(UnitFactionGroup, 'player')
    state.faction = okF and faction or nil
    state.name = hooks.Name
    local function rewarded(id)
        local q = E and E.QuestState and E.QuestState(id)
        return type(q) == 'table' and q.rewarded == true
    end
    state.done = rewarded
    state.specialDone = W.SpecialDone(E and E.state, rewarded)
    return state
end
-- Special Deliveries: false while it is open in the quest log, or while a candidate ID the client names
-- "Special Deliveries" is not yet rewarded; true once such an ID is rewarded; nil when GF can't tell.
-- snapshot.quests: {[id] = {title, ...}} (Main.lua's quest log snapshot); rewarded(id) -> true when completed.
function W.SpecialDone(snapshot, rewarded, titleOf)
    for _, q in pairs(type(snapshot) == 'table' and type(snapshot.quests) == 'table' and snapshot.quests or NONE) do
        if type(q) == 'table' and q.title == W.SPECIAL_TITLE then return false end
    end
    titleOf = titleOf or function(id)
        local api = C_QuestLog and C_QuestLog.GetTitleForQuestID
        if type(api) ~= 'function' then return nil end
        local ok, title = pcall(api, id)
        return ok and title or nil
    end
    local open
    for _, id in ipairs(W.SPECIAL_CANDIDATES) do
        if titleOf(id) == W.SPECIAL_TITLE then
            if rewarded(id) then return true end
            open = false
        end
    end
    return open
end
-- The Farming tab's card: nil for a character with no crafting profession.
function W.Card(state)
    state = state or W.LiveState()
    if not state or not W.IsCrafter(state) then return nil end
    local section = W.Section(state)
    local lines = W.Lines(section)
    -- Closed, the card shows the cheapest writ, or why there is none.
    local summary = section.rows[1] and lines[section.special and 2 or 1] or section.message
    return {title = section.faction and ('Writs for ' .. section.faction) or 'Writs', lines = lines, summary = summary, section = section}
end
