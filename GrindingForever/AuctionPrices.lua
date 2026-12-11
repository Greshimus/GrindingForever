-- Auction prices GF saves for itself (skillup-chance ticket 03). GF never assumes another addon: it notes the lowest
-- unit buyout of every item the player looks at in the auction house (item searches give the stack size; the
-- browse list's lowest price can be a whole stack's, so it is not used), and a "Scan profession prices" button on the auction house
-- searches the reagents and crafted items GF uses for the player's characters on this realm: recipes a character knows,
-- or can learn up to its skill cap and that still give skill-ups, crafted items in the bags, and the writs (crafting
-- plan ticket 14; it was every recipe from 1 to 300). An item with no listings is skipped for 3 days.
-- Prices are shared by all the player's characters on the same realm and faction (account-wide save); a scan cut
-- short by closing the auction house picks up where it stopped. While Auctionator or TradeSkillMaster is loaded,
-- GF steps aside: no button, no saving, and GF's price readers use that addon's prices instead.
--
-- This client has the newer auction house (AuctionHouseFrame, C_AuctionHouse): searches go one item at a time
-- through C_AuctionHouse.SendSearchQuery, sorted by price, as the throttle allows.
local _, ns = ...
local E = ns.Forever
local A = {}
ns.AuctionPrices = A

-- An item nobody is selling may get no answer at all, so the wait for one is short.
local MAX_PRICES, WAIT_SECONDS, TICK, EMPTY_DAYS = 4000, 1.5, 0.25, 3
local account

local function call(fn, ...)
    if type(fn) ~= 'function' then return end
    if E and E.Call then return E.Call(fn, ...) end
    local ok, a, b, c, d = pcall(fn, ...)
    if ok then return a, b, c, d end
end
local function num(value) if type(value) == 'number' and value == value and value > 0 and value < math.huge then return value end end
local function say(text) if ns.Print then ns.Print(text) end end

-- ---------------------------------------------------------------- the account-wide save
function A.StepAside()
    return (Auctionator and Auctionator.API and Auctionator.API.v1) ~= nil or TSM_API ~= nil
end
local function realm() local r = call(GetRealmName) return type(r) == 'string' and r ~= '' and r or 'Realm' end
local function faction() local f = call(UnitFactionGroup, 'player') return type(f) == 'string' and f or 'Neutral' end
function A.Key() return realm() .. '-' .. faction() end

function A.Account()
    if not account then
        account = type(GrindingForeverAccountDB) == 'table' and GrindingForeverAccountDB or {}
        GrindingForeverAccountDB = account
        account.version = 1
        account.characters = type(account.characters) == 'table' and account.characters or {}
        account.prices = type(account.prices) == 'table' and account.prices or {}
        account.scans = type(account.scans) == 'table' and account.scans or {}
        account.empty = type(account.empty) == 'table' and account.empty or {}
    end
    return account
end
-- This realm and faction's price table: {[itemID] = {p = copper per unit, t = time seen}}.
function A.Prices()
    local a, key = A.Account(), A.Key()
    if type(a.prices[key]) ~= 'table' then a.prices[key] = {} end
    return a.prices[key]
end

-- Items whose last search found no listings, by realm and faction: {[itemID] = time searched}.
local function emptyItems()
    local a, key = A.Account(), A.Key()
    if type(a.empty[key]) ~= 'table' then a.empty[key] = {} end
    return a.empty[key]
end
function A.RecentlyEmpty(itemID)
    local t = num(emptyItems()[itemID])
    return t ~= nil and (call(time) or 0) - t < EMPTY_DAYS * 86400
end
local function noteEmpty(itemID) if num(itemID) then emptyItems()[itemID] = call(time) or 0 end end

local function trim(prices)
    local count, oldest, oldestT = 0, nil, nil
    for item, v in pairs(prices) do
        count = count + 1
        if not oldestT or (v.t or 0) < oldestT then oldest, oldestT = item, v.t or 0 end
    end
    if count > MAX_PRICES and oldest then prices[oldest] = nil end
end
function A.Record(itemID, unit)
    itemID, unit = num(itemID), num(unit)
    if not itemID or not unit or A.StepAside() then return end
    local prices = A.Prices()
    local fresh = prices[itemID] == nil
    prices[itemID] = {p = math.floor(unit + 0.5), t = call(time) or 0}
    emptyItems()[itemID] = nil
    if fresh then trim(prices) end
    local plan = ns.QuestPlan
    if plan then plan.priceStamp, plan.cache, plan.road = (plan.priceStamp or 0) + 1, nil, nil end
end

-- GF's readers (QuestPlan, ProfessionProgression) look in E.db.auctionPrices: point it at the shared table, and take
-- it off again at logout so each character's own save does not carry a copy.
local function linkCharacterData()
    if type(E and E.db) ~= 'table' then return false end
    local shared, own = A.Prices(), E.db.auctionPrices
    if type(own) == 'table' and own ~= shared then
        for item, v in pairs(own) do
            if type(v) == 'table' and num(v.p) and (not shared[item] or (shared[item].t or 0) < (v.t or 0)) then shared[item] = v end
        end
    end
    E.db.auctionPrices = shared
    return true
end

-- This character's professions, so a scan on any character covers them all.
local professionIDs = {Alchemy = 171, Blacksmithing = 164, Cooking = 185, Enchanting = 333, Engineering = 202,
    ['First Aid'] = 129, Leatherworking = 165, Tailoring = 197}
function A.RecordCharacter()
    local name = call(UnitName, 'player')
    if type(name) ~= 'string' then return end
    local skills = E and type(E.state) == 'table' and type(E.state.skills) == 'table' and E.state.skills
    if not skills then return end
    local professions = {}
    for profession in pairs(professionIDs) do
        local skill = skills[profession]
        if type(skill) == 'table' and num(skill.rank) then professions[profession] = {rank = skill.rank, cap = skill.cap} end
    end
    -- The recipes this character knows, so a scan on another character still covers them.
    local known = {}
    local isKnown = E and E.Known
    if type(isKnown) == 'function' then
        for id, recipe in pairs(type(E.recipes) == 'table' and E.recipes or {}) do
            if type(recipe) == 'table' and professions[recipe.profession] and isKnown(recipe) == true then known[id] = true end
        end
    end
    local realms = A.Account().characters
    realms[realm()] = type(realms[realm()]) == 'table' and realms[realm()] or {}
    realms[realm()][name] = {faction = faction(), professions = professions, known = known}
end

-- ---------------------------------------------------------------- what a scan covers
-- What GF uses for the player's characters on this realm (crafting plan ticket 14):
-- * a recipe a character knows (Worth buying prices any known recipe), whatever its skill;
-- * a recipe it can learn up to its skill cap that isn't gray at its rank (the skill-up path prices those);
-- * a crafted item of those professions in the bags (the Auction list prices it), without its reagents;
-- * the Craftsman's Writs once any character has a profession.
-- A character saved before skill caps were remembered keeps every recipe of its professions.
local function inScope(character, profession, id, required)
    local skill = type(character.professions) == 'table' and character.professions[profession]
    if type(skill) ~= 'table' then return false end
    if character.live then
        local recipe = E and type(E.recipes) == 'table' and E.recipes[id]
        if recipe and type(E.Known) == 'function' and E.Known(recipe) == true then return true end
    elseif type(character.known) == 'table' and character.known[id] then return true end
    local cap, rank = num(skill.cap), num(skill.rank) or 0
    if not cap then return true end
    if (num(required) or 1) > cap then return false end
    local progression = ns.ProfessionProgression
    local threshold = progression and progression.Thresholds and call(progression.Thresholds, id)
    local gray = type(threshold) == 'table' and num(threshold.gray)
    return not gray or gray > rank
end
local function bagCount(id)
    local count = (C_Item and C_Item.GetItemCount) or GetItemCount
    return num(call(count, id)) or 0
end
function A.ScanItems()
    local characters, me = {}, call(UnitName, 'player')
    for name, character in pairs(A.Account().characters[realm()] or {}) do
        if type(character) == 'table' and type(character.professions) == 'table' and next(character.professions) then
            characters[#characters + 1] = {professions = character.professions, known = character.known, live = name == me}
        end
    end
    local function wanted(profession, id, required)
        for _, character in ipairs(characters) do
            if inScope(character, profession, id, required) then return true end
        end
        return false
    end
    local function anyHas(profession)
        for _, character in ipairs(characters) do if character.professions[profession] then return true end end
        return false
    end
    local items, seen = {}, {}
    local function add(id) id = num(id) if id and not seen[id] then seen[id] = true; items[#items + 1] = id end end
    local inBags = {}
    local function product(id) id = num(id) if id and inBags[id] == nil then inBags[id] = bagCount(id) > 0 end; if id and inBags[id] then add(id) end end
    local facts = ns.RecipeSourceFacts
    local ingredients = facts and facts.ingredients or {}
    for _, row in ipairs(facts and facts.recipes or {}) do
        local profession = facts.professions[row[1]]
        if profession and anyHas(profession) then
            if wanted(profession, row[2], row[4]) then
                add(row[6])
                for _, entry in ipairs(ingredients[row[2]] or {}) do add(entry[1]) end
            else
                product(row[6])
            end
        end
    end
    for id, recipe in pairs(E and E.recipes or {}) do
        if type(recipe) == 'table' and recipe.profession and anyHas(recipe.profession) then
            if wanted(recipe.profession, id, recipe.requiredSkill) then
                add(recipe.productID)
                for item in pairs(type(recipe.reagents) == 'table' and recipe.reagents or {}) do add(item) end
                for _, entry in ipairs(ingredients[id] or {}) do add(entry[1]) end
            else
                product(recipe.productID)
            end
        end
    end
    -- Craftsman's Writs for the Farming tab's Writs section (repeatables 09): the writs this character can still hand
    -- in; a writ's crafted item is a follow-up, searched only once the writ turns out to be listed (crafting-plan 17).
    local follow = {}
    local writs = ns.Writs
    if #characters > 0 and writs and writs.ScanItems then
        local state
        if writs.LiveState then
            local ok, live = pcall(writs.LiveState)
            state = ok and live or nil
        end
        local writItems, writFollow = writs.ScanItems(state)
        for _, id in ipairs(writItems or {}) do add(id) end
        for writ, item in pairs(writFollow or {}) do if not seen[item] then follow[writ] = item end end
    end
    table.sort(items)
    return items, follow
end

-- ---------------------------------------------------------------- reading results
local PRICE_SORT
local function priceSort()
    if not PRICE_SORT then
        local order = Enum and Enum.AuctionHouseSortOrder and Enum.AuctionHouseSortOrder.Price or 0
        PRICE_SORT = {{sortOrder = order, reverseSort = false}}
    end
    return PRICE_SORT
end
-- The lowest price per unit among an item's search results.
function A.LowestItemResult(itemKey)
    local house = C_AuctionHouse
    if not house or type(itemKey) ~= 'table' then return end
    local low
    for index = 1, num(call(house.GetNumItemSearchResults, itemKey)) or 0 do
        local info = call(house.GetItemSearchResultInfo, itemKey, index)
        local buyout = type(info) == 'table' and num(info.buyoutAmount)
        if buyout and not info.containsOwnerItem then
            local unit = buyout / (num(info.quantity) or 1)
            if not low or unit < low then low = unit end
        end
    end
    return low
end
function A.LowestCommodityResult(itemID)
    local house = C_AuctionHouse
    if not house then return end
    local low
    for index = 1, num(call(house.GetNumCommoditySearchResults, itemID)) or 0 do
        local info = call(house.GetCommoditySearchResultInfo, itemID, index)
        local unit = type(info) == 'table' and num(info.unitPrice)
        if unit and not info.containsOwnerItem and (not low or unit < low) then low = unit end
    end
    return low
end

-- ---------------------------------------------------------------- the scan
local scan -- {items, index, waiting, sentAt}
local button
local function savedScan()
    local scans, key = A.Account().scans, A.Key()
    return scans[key], scans, key
end
local function updateButton()
    if not button then return end
    if scan then button:SetText(('Scanning %d / %d (click to stop)'):format(math.min(scan.index, #scan.items), #scan.items))
    else
        local saved = savedScan()
        button:SetText(saved and saved.index <= #saved.items and ('Resume price scan (%d / %d)'):format(saved.index - 1, #saved.items)
            or 'Scan profession prices')
    end
end
local function finish(done)
    if not scan then return end
    local _, scans, key = savedScan()
    if done then
        scans[key] = nil
        say(('Price scan done: %d items checked.'):format(#scan.items))
    else
        scans[key] = {items = scan.items, index = scan.index}
    end
    scan = nil
    updateButton()
end
-- Skipped without a search: never on the auction house (bind on pickup, quest items), or no listings lately.
local function skip(itemID) return A.Unsellable(itemID) or A.RecentlyEmpty(itemID) end
-- A writ's crafted item is searched right after the writ, once the writ has a price the Writs card doesn't call old
-- (14 days or newer): one just found in this scan, or one saved earlier (crafting-plan 17). Returns that item, now
-- marked queued, or nil. follow = {[writ] = crafted item}; queued = {[item] = true} for items already in the scan.
local function writFollowUp(writ, follow, queued)
    local item = follow and follow[writ]
    if not item or queued[item] or skip(item) then return nil end
    local seen = A.Prices()[writ]
    local days = ns.Writs and ns.Writs.OLD_DAYS or 14
    if not seen or ((call(time) or 0) - (num(seen.t) or 0)) / 86400 > days then return nil end
    queued[item] = true
    return item
end
local function advance()
    if not scan then return end
    local item = writFollowUp(scan.items[scan.index], scan.follow, scan.queued)
    if item then table.insert(scan.items, scan.index + 1, item) end
    scan.index, scan.waiting = scan.index + 1, nil
    local _, scans, key = savedScan()
    scans[key] = {items = scan.items, index = scan.index}
    if scan.index > #scan.items then finish(true) else updateButton() end
end
-- Items that can never be on the auction house (bind on pickup, quest items): no search needed.
-- Unknown until the game has the item's details; then it is searched like any other.
function A.Unsellable(itemID)
    if type(GetItemInfo) ~= 'function' then return false end
    local info = {pcall(GetItemInfo, itemID)}
    local bind = info[1] and info[15]
    return bind == 1 or bind == 4
end
local function ready()
    local house = C_AuctionHouse
    return house and (not house.IsThrottledMessageSystemReady or call(house.IsThrottledMessageSystemReady) == true)
end
function A.Tick(now)
    if not scan then return end
    now = now or call(GetTime) or 0
    if scan.waiting then
        if now - scan.sentAt > WAIT_SECONDS then noteEmpty(scan.waiting); advance() end
        return
    end
    if not ready() then return end
    local itemID = scan.items[scan.index]
    if itemID and skip(itemID) then advance() return end
    local house = C_AuctionHouse
    local key = itemID and call(house.MakeItemKey, itemID)
    if not key then advance() return end
    scan.waiting, scan.sentAt, scan.key = itemID, now, key
    call(house.SendSearchQuery, key, priceSort(), true)
end

function A.StartScan()
    if scan or A.StepAside() then return false end
    A.RecordCharacter()
    local saved, scans, key = savedScan()
    local wanted, follow = A.ScanItems()
    -- Every item in the list is a real search: ones the scan would skip at once are left out of its count. A skipped
    -- writ's crafted item still goes in its place when the writ's saved price counts. Fills `queued` as it goes.
    local queued = {}
    local function realSearches(list)
        local out = {}
        for _, id in ipairs(list) do
            if skip(id) then
                local item = writFollowUp(id, follow, queued)
                if item then out[#out + 1] = item end
            elseif not queued[id] then
                out[#out + 1] = id; queued[id] = true
            end
        end
        return out
    end
    if saved and type(saved.items) == 'table' and num(saved.index) and saved.index <= #saved.items then
        -- Resume with what is still to do and still wanted (a scan saved before ticket 14 held every recipe), writs'
        -- crafted items already queued included.
        local stillWanted = {}
        for _, id in ipairs(wanted) do stillWanted[id] = true end
        for _, item in pairs(follow) do stillWanted[item] = true end
        local items = {}
        for i = saved.index, #saved.items do
            if stillWanted[saved.items[i]] then items[#items + 1] = saved.items[i] end
        end
        items = realSearches(items)
        if #items == 0 then scans[key] = nil; say('Price scan done.'); updateButton(); return false end
        scan = {items = items, index = 1, follow = follow, queued = queued}
        scans[key] = {items = items, index = 1}
    else
        local items = realSearches(wanted)
        if #items == 0 then
            say(#wanted == 0 and 'No professions to scan prices for yet.' or 'Price scan done: no items need a search today.')
            return false
        end
        scan = {items = items, index = 1, follow = follow, queued = queued}
        scans[key] = {items = items, index = 1}
    end
    updateButton()
    return true
end
function A.StopScan() finish(false) end
function A.Scanning() return scan end

local function onResults(itemID, unit)
    if unit then A.Record(itemID, unit)
    elseif scan and scan.waiting == itemID then noteEmpty(itemID) end
    if scan and scan.waiting == itemID then advance() end
end

-- ---------------------------------------------------------------- the button on the auction house
local function wanted()
    return not A.StepAside() and not (E and type(E.db) == 'table' and E.db.professionWindowOff)
end
local function showButton()
    local house = AuctionHouseFrame
    if not house then return end
    if not button then
        button = CreateFrame('Button', nil, house, 'UIPanelButtonTemplate')
        button:SetSize(230, 22)
        -- Just below the window's bottom-right edge, in line with the Buy/Sell/Auctions tabs:
        -- clear of Filter and Search, and of every tab's own controls.
        button:SetPoint('TOPRIGHT', house, 'BOTTOMRIGHT', -6, -2)
        button:SetScript('OnClick', function() if scan then A.StopScan() else A.StartScan() end end)
        button:SetScript('OnUpdate', function(_, elapsed)
            A.elapsed = (A.elapsed or 0) + elapsed
            if A.elapsed >= TICK then A.elapsed = 0; A.Tick() end
        end)
    end
    button:SetShown(wanted())
    updateButton()
end
A.ShowButton = showButton

local events = type(CreateFrame) == 'function' and CreateFrame('Frame')
if events then
    for _, event in ipairs({'ADDON_LOADED', 'PLAYER_LOGIN', 'PLAYER_LOGOUT', 'SKILL_LINES_CHANGED', 'AUCTION_HOUSE_SHOW',
        'AUCTION_HOUSE_CLOSED', 'ITEM_SEARCH_RESULTS_UPDATED', 'COMMODITY_SEARCH_RESULTS_UPDATED',
        'AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED'}) do
        pcall(events.RegisterEvent, events, event)
    end
    events:SetScript('OnEvent', function(_, event, arg)
        if event == 'ADDON_LOADED' then
            if arg == 'GrindingForever' then A.Account() end
        elseif event == 'PLAYER_LOGIN' then
            -- GF's character data is set up on this same event; link once it is there.
            local function link(tries)
                if linkCharacterData() then A.RecordCharacter()
                elseif tries > 0 and C_Timer and C_Timer.After then C_Timer.After(1, function() link(tries - 1) end) end
            end
            link(10)
        elseif event == 'PLAYER_LOGOUT' then
            if scan then finish(false) end
            A.RecordCharacter()
            if E and type(E.db) == 'table' and E.db.auctionPrices == A.Prices() then E.db.auctionPrices = nil end
        elseif event == 'SKILL_LINES_CHANGED' then
            A.RecordCharacter()
        elseif event == 'AUCTION_HOUSE_SHOW' then
            showButton()
        elseif event == 'AUCTION_HOUSE_CLOSED' then
            if scan then finish(false) end
        elseif event == 'ITEM_SEARCH_RESULTS_UPDATED' then
            local itemID = type(arg) == 'table' and arg.itemID
            if itemID then onResults(itemID, A.LowestItemResult(arg)) end
        elseif event == 'COMMODITY_SEARCH_RESULTS_UPDATED' then
            if num(arg) then onResults(arg, A.LowestCommodityResult(arg)) end
        elseif event == 'AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED' then
            if scan and scan.waiting then scan.waiting = nil end -- send the same item again
        end
    end)
end
