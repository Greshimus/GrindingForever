-- Auction prices GF saves for itself (skillup-chance 03, vendor-flips 01). GF never assumes another addon.
-- * "Scan auction house" on the auction house reads every listing at once (C_AuctionHouse.ReplicateItems), at most
--   once every 15 minutes: the game's own limit, kept account-wide, so between reads the button is greyed out with
--   "ready in N min". Rows are read a batch per frame so the game keeps running. For each item GF keeps the lowest
--   unit buyout of that read (buyout / count); bids and the player's own listings don't count, and an item with no
--   buyout listing keeps its old price (ADR 0007: one latest price per item, no history).
-- * The read's buyout listings stay in memory for vendor flips until the next read, closing the auction house or
--   logout. They are never saved.
-- * Any item search the player makes in the auction house records that item's lowest unit buyout too, and what it
--   showed is kept until the next read (vendor-flips 02: a Worth buying flip row drops off once its search shows no
--   listing under the vendor price).
-- * Every listable item's tooltip says "AH: 1s 20c each, 14s 40c for 12" for the stack hovered, "AH: 1s 20c" for one,
--   or "AH: not seen"; no line for an item that can't be listed (bind on pickup, quest item, soulbound).
-- Prices are shared by all the player's characters on the same realm and faction (account-wide save). While
-- Auctionator or TradeSkillMaster is loaded, GF steps aside: no button, no read, no saving, no tooltip line, and GF's
-- price readers use that addon's prices instead.
local _, ns = ...
local E = ns.Forever
local A = {}
ns.AuctionPrices = A
local floor, min, max, ceil = math.floor, math.min, math.max, math.ceil

A.READ_EVERY = 15 * 60 -- seconds between whole-house reads (the game allows one every 15 minutes, account-wide)
local BATCH = 250      -- rows read per frame
local LOAD_WAIT = 2    -- seconds to wait, after the last row, for items whose details hadn't loaded
local RETRY = 0.4      -- seconds between asks for an item's details
local ANSWER_WAIT = 120 -- seconds to wait for the house to arrive before giving up
local account

local function call(fn, ...)
    if type(fn) ~= 'function' then return end
    if E and E.Call then return E.Call(fn, ...) end
    local ok, a, b, c, d = pcall(fn, ...)
    if ok then return a, b, c, d end
end
local function public(v) return not (E and E.Public) or E.Public(v) end
local function num(value)
    if public(value) and type(value) == 'number' and value == value and value > 0 and value < math.huge then return value end
end
local function say(text) if ns.Print then ns.Print(text) end end
local function clock() return call(GetTime) or 0 end
-- Every return value (E.Call keeps 14; a listing row has 18).
local function all(ok, ...) if ok then return ... end end
local function callAll(fn, ...) if type(fn) == 'function' then return all(pcall(fn, ...)) end end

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
        account.prices = type(account.prices) == 'table' and account.prices or {}
        -- Left by the one-item-at-a-time profession scan (before vendor-flips 01).
        account.scans, account.empty, account.characters = nil, nil, nil
    end
    return account
end
-- This realm and faction's price table: {[itemID] = {p = copper per unit, t = time seen}}.
function A.Prices()
    local a, key = A.Account(), A.Key()
    if type(a.prices[key]) ~= 'table' then a.prices[key] = {} end
    return a.prices[key]
end

-- New prices: the plan and the crafting lists recompute.
local function pricesChanged()
    local plan = ns.QuestPlan
    if plan then plan.priceStamp, plan.cache, plan.road = (plan.priceStamp or 0) + 1, nil, nil end
end
-- A price under half a copper (100 for 40c) is kept as 1c, never as 0 (no price).
local function store(prices, itemID, unit, t) prices[itemID] = {p = max(1, floor(unit + 0.5)), t = t} end
function A.Record(itemID, unit)
    itemID, unit = num(itemID), num(unit)
    if not itemID or not unit or A.StepAside() then return end
    store(A.Prices(), itemID, unit, call(time) or 0)
    pricesChanged()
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

-- ---------------------------------------------------------------- searches the player makes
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

-- ---------------------------------------------------------------- the whole-house read
-- read: {phase = 'asked' | 'reading' | 'loading', at, total, index, low = {[item] = unit}, listings, pending, ...}
-- searched: {[item] = the lowest unit price its latest search since the read showed, or false for none}; searchStamp
-- counts the changes (the Worth buying panel redraws on it); searchingFor: the item the panel last searched by name.
local read, listings, searched, searchingFor
local searchStamp = 0
local button

-- Seconds until the next read is allowed (0: now).
function A.ReadyIn()
    local last = num(A.Account().lastRead)
    if not last then return 0 end
    return max(0, last + A.READ_EVERY - (call(time) or 0))
end
function A.Reading() return read end
-- The latest read's buyout listings {{item, count, buyout, link}}, or nil once the auction house closed.
function A.Listings() return listings end
-- What the item's latest search since the read showed (vendor-flips 02: a flip row drops off once its search shows no
-- listing under the vendor price): the lowest unit price, false for no listing, nil when not searched since the read.
function A.Searched(item) return searched and searched[item] end
function A.SearchStamp() return searchStamp end
-- The Worth buying panel searches an item by name (a browse search): its results say whether that item is listed.
function A.SearchingFor(item) searchingFor = num(item) end
-- Whether a search's results are all in (an old client without the check: yes).
local function resultsComplete(hasFull, arg)
    if type(hasFull) ~= 'function' then return true end
    return call(hasFull, arg) ~= false
end
-- A search's results: its lowest unit price is the item's price, and is kept as what the search showed. No result
-- counts as "none listed" only once the results are all in. A search that shows none changes no price, so it only
-- redraws the panel, not GF's plan.
local function searchShowed(itemID, low, complete)
    itemID = num(itemID)
    if not itemID or A.StepAside() then return end
    if not low and not complete then return end
    searched = searched or {}
    searched[itemID] = low or false
    searchStamp = searchStamp + 1
    if low then A.Record(itemID, low) end
end
-- A name search lists each matching item (one row per item and suffix) with its lowest unit buyout (minPrice).
local function browseShowed()
    local house = C_AuctionHouse
    local results = house and call(house.GetBrowseResults)
    if type(results) ~= 'table' then return end
    local low = {}
    for _, r in ipairs(results) do
        local item = type(r) == 'table' and type(r.itemKey) == 'table' and num(r.itemKey.itemID)
        local price = item and num(r.minPrice)
        if price and (not low[item] or price < low[item]) then low[item] = price end
    end
    for item, price in pairs(low) do searchShowed(item, price, true) end
    if searchingFor and not low[searchingFor] then
        searchShowed(searchingFor, nil, resultsComplete(house.HasFullBrowseResults))
    end
end
-- One item's own results. Items with a random suffix ("of the Monkey") are searched one suffix at a time, while the
-- read counts every suffix as one item: only a search without a suffix speaks for the whole item.
local function itemShowed(itemKey)
    local house = C_AuctionHouse
    if type(itemKey) ~= 'table' or not itemKey.itemID then return end
    local low = A.LowestItemResult(itemKey)
    if (num(itemKey.itemSuffix) or 0) ~= 0 then A.Record(itemKey.itemID, low); return end
    searchShowed(itemKey.itemID, low, resultsComplete(house and house.HasFullItemSearchResults, itemKey))
end
local function commodityShowed(itemID)
    local house = C_AuctionHouse
    searchShowed(itemID, A.LowestCommodityResult(itemID), resultsComplete(house and house.HasFullCommoditySearchResults, itemID))
end

local function buttonState()
    if read then
        if read.phase == 'reading' then return ('Reading the auction house... %d%%'):format(floor(100 * read.index / max(1, read.total))), false end
        return 'Reading the auction house...', false
    end
    local wait = A.ReadyIn()
    if wait > 0 then return ('Scan auction house (ready in %d min)'):format(ceil(wait / 60)), false end
    return 'Scan auction house', true
end
local function updateButton()
    if not button then return end
    local text, enabled = buttonState()
    if button.shownText ~= text then button.shownText = text; button:SetText(text) end
    if button.SetEnabled then button:SetEnabled(enabled) end
end

local function stop(message)
    read = nil
    if message then say(message) end
    updateButton()
end
function A.StartRead()
    if read or A.StepAside() or A.ReadyIn() > 0 then return false end
    local house = C_AuctionHouse
    if not house or type(house.ReplicateItems) ~= 'function' then return false end
    A.Account().lastRead = call(time) or 0
    -- The game counts the 15 minutes from this call, whether or not the house arrives.
    read = {phase = 'asked', at = clock(), me = call(UnitName, 'player')}
    call(house.ReplicateItems)
    updateButton()
    return true
end

-- One row: false while its item details are still loading.
local function readRow(index)
    local _, _, count, _, _, _, _, _, _, buyout, _, _, _, owner, _, _, item, loaded = callAll(read.info, index)
    item = num(item)
    if not item then return true end
    if not loaded then
        local exists = C_Item and C_Item.DoesItemExistByID and call(C_Item.DoesItemExistByID, item)
        if exists == false then return true end
        return false, item
    end
    count, buyout = num(count), num(buyout)
    if not count or not buyout or (owner ~= nil and owner == read.me) then return true end
    local unit = buyout / count
    if not read.low[item] or unit < read.low[item] then read.low[item] = unit end
    -- The row's own link prices the very item listed (a random-suffix sword) for vendor flips (crafting-plan 26).
    local link = read.link and call(read.link, index)
    read.listings[#read.listings + 1] = {item = item, count = count, buyout = buyout, link = type(link) == 'string' and public(link) and link or nil}
    return true
end
local function askLoad(item)
    if C_Item and C_Item.RequestLoadItemDataByID then call(C_Item.RequestLoadItemDataByID, item) end
end

local function finish()
    local prices, t, n = A.Prices(), call(time) or 0, 0
    for item, unit in pairs(read.low) do
        store(prices, item, unit, t)
        n = n + 1
    end
    listings, searched, searchStamp = read.listings, nil, searchStamp + 1
    pricesChanged()
    stop(('Auction house read: %d items priced.'):format(n))
end

-- One frame of the read.
function A.Step(now)
    if not read then return end
    now = now or clock()
    if read.phase == 'asked' then
        if now - read.at > ANSWER_WAIT then stop('The auction house sent no listings; prices unchanged.') end
        return
    end
    if read.phase == 'reading' then
        local last = min(read.index + BATCH, read.total) - 1
        for index = read.index, last do
            local done, item = readRow(index)
            if not done then read.pending[#read.pending + 1] = index; askLoad(item) end
        end
        read.index = last + 1
        if read.index >= read.total then read.phase, read.deadline, read.asked = 'loading', now + LOAD_WAIT, now end
        updateButton()
        return
    end
    -- loading: rows whose item details weren't there yet, asked for again now and then until the wait is over.
    if now - read.asked >= RETRY or now >= read.deadline then
        local again = now - read.asked >= RETRY
        if again then read.asked = now end
        local still = {}
        for _, index in ipairs(read.pending) do
            local done, item = readRow(index)
            if not done then still[#still + 1] = index; if again then askLoad(item) end end
        end
        read.pending = still
    end
    if #read.pending == 0 or now >= read.deadline then finish() end
end

local function houseArrived()
    if not read or read.phase ~= 'asked' then return end
    read.phase, read.index, read.low, read.listings, read.pending = 'reading', 0, {}, {}, {}
    read.total = num(call(C_AuctionHouse.GetNumReplicateItems)) or 0
    read.info, read.link = C_AuctionHouse.GetReplicateItemInfo, C_AuctionHouse.GetReplicateItemLink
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
        button:SetSize(260, 22)
        -- Just below the window's bottom-right edge, in line with the Buy/Sell/Auctions tabs:
        -- clear of Filter and Search, and of every tab's own controls.
        button:SetPoint('TOPRIGHT', house, 'BOTTOMRIGHT', -6, -2)
        button:SetScript('OnClick', function() if wanted() then A.StartRead() end end)
    end
    button:SetShown(wanted())
    updateButton()
end
A.ShowButton = showButton

-- ---------------------------------------------------------------- the tooltip line
-- Coin as the crafting lists write it ("1g 23s 45c"); CraftingMarket.lua always loads with GF.
local function coin(copper)
    local CM = ns.CraftingMarket
    if CM and CM.Coin then return CM.Coin(copper) end
    return floor(copper + 0.5) .. 'c'
end
-- "AH: 1s 20c each, 14s 40c for 12", "AH: 1s 20c", "AH: not seen".
function A.TooltipText(item, count)
    local seen = A.Prices()[item]
    local p = type(seen) == 'table' and num(seen.p)
    if not p then return 'AH: not seen' end
    count = num(count) or 1
    if count <= 1 then return 'AH: ' .. coin(p) end
    return ('AH: %s each, %s for %d'):format(coin(p), coin(p * count), count)
end

local BOUND_TEXT = {'ITEM_SOULBOUND', 'ITEM_BIND_ON_PICKUP', 'ITEM_BIND_QUEST', 'ITEM_ACCOUNTBOUND',
    'ITEM_BNETACCOUNTBOUND', 'ITEM_BIND_TO_ACCOUNT', 'ITEM_BIND_TO_BNETACCOUNT'}
local function boundLine(text)
    if type(text) ~= 'string' or not public(text) then return false end
    for _, name in ipairs(BOUND_TEXT) do
        local s = _G[name]
        if type(s) == 'string' and s ~= '' and text == s then return true end
    end
    return false
end
-- The tooltip says the item is bound (soulbound in that slot, bind on pickup, quest item).
local function saysBound(tip, data)
    if type(data) == 'table' and type(data.lines) == 'table' then
        for _, line in ipairs(data.lines) do
            if type(line) == 'table' and boundLine(line.leftText) then return true end
        end
    end
    local name = type(tip.GetName) == 'function' and call(tip.GetName, tip)
    if type(name) == 'string' then
        for i = 2, min(num(call(tip.NumLines, tip)) or 0, 8) do
            local left = _G[name .. 'TextLeft' .. i]
            if left and left.GetText and boundLine(call(left.GetText, left)) then return true end
        end
    end
    return false
end
-- The hovered stack's count and whether that very item is bound, when the game says.
local function stack(tip, data)
    local guid = type(data) == 'table' and data.guid
    if guid and C_Item and C_Item.GetItemLocation then
        local location = call(C_Item.GetItemLocation, guid)
        if location then
            return num(C_Item.GetStackCount and call(C_Item.GetStackCount, location)),
                C_Item.IsBound and call(C_Item.IsBound, location) == true
        end
    end
    local info = type(tip.GetPrimaryTooltipInfo) == 'function' and call(tip.GetPrimaryTooltipInfo, tip)
    local args = type(info) == 'table' and type(info.getterArgs) == 'table' and info.getterArgs
    if args and info.getterName == 'GetBagItem' and C_Container and C_Container.GetContainerItemInfo then
        local slot = call(C_Container.GetContainerItemInfo, args[1], args[2])
        if type(slot) == 'table' then return num(slot.stackCount), slot.isBound == true end
    end
end
local function tooltipItem(tip, data)
    if type(data) == 'table' and num(data.id) then return data.id end
    local _, link = call(tip.GetItem, tip)
    if type(link) ~= 'string' or not public(link) then return nil end
    return tonumber(link:match('item:(%d+)'))
end
-- Never on the auction house whatever the slot: bind on pickup (1) or quest item (4).
local function neverListed(item)
    local info = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local bind = select(14, callAll(info, item))
    return bind == 1 or bind == 4
end
function A.AddToTooltip(tip, data)
    if type(tip) ~= 'table' or type(tip.AddLine) ~= 'function' or A.StepAside() then return end
    local item = tooltipItem(tip, data)
    if not item or neverListed(item) then return end
    local count, bound = stack(tip, data)
    if bound or saysBound(tip, data) then return end
    tip:AddLine(A.TooltipText(item, count), 1, 1, 1)
end

do
    local processor = _G.TooltipDataProcessor
    if processor and processor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
        pcall(processor.AddTooltipPostCall, Enum.TooltipDataType.Item, A.AddToTooltip)
    else
        for _, name in ipairs({'GameTooltip', 'ItemRefTooltip'}) do
            local tip = _G[name]
            if tip and tip.HookScript then pcall(tip.HookScript, tip, 'OnTooltipSetItem', A.AddToTooltip) end
        end
    end
end

-- ---------------------------------------------------------------- events
local events = type(CreateFrame) == 'function' and CreateFrame('Frame')
local onUpdate
if events then
    for _, event in ipairs({'ADDON_LOADED', 'PLAYER_LOGIN', 'PLAYER_LOGOUT', 'AUCTION_HOUSE_SHOW', 'AUCTION_HOUSE_CLOSED',
        'REPLICATE_ITEM_LIST_UPDATE', 'ITEM_SEARCH_RESULTS_UPDATED', 'COMMODITY_SEARCH_RESULTS_UPDATED',
        'AUCTION_HOUSE_BROWSE_RESULTS_UPDATED'}) do
        pcall(events.RegisterEvent, events, event)
    end
    -- While the auction house is open: a batch of rows each frame during a read, and "ready in N min" kept current.
    local wait = 0
    onUpdate = function(_, elapsed)
        if read then A.Step() end
        wait = wait + (elapsed or 0)
        if wait >= 1 then wait = 0; if not read then updateButton() end end
    end
    events:SetScript('OnEvent', function(_, event, arg)
        if event == 'ADDON_LOADED' then
            if arg == 'GrindingForever' then A.Account() end
        elseif event == 'PLAYER_LOGIN' then
            -- GF's character data is set up on this same event; link once it is there.
            local function link(tries)
                if not linkCharacterData() and tries > 0 and C_Timer and C_Timer.After then
                    C_Timer.After(1, function() link(tries - 1) end)
                end
            end
            link(10)
        elseif event == 'PLAYER_LOGOUT' then
            read, listings, searched, searchingFor = nil, nil, nil, nil
            if E and type(E.db) == 'table' and E.db.auctionPrices == A.Prices() then E.db.auctionPrices = nil end
        elseif event == 'AUCTION_HOUSE_SHOW' then
            showButton()
            events:SetScript('OnUpdate', onUpdate)
        elseif event == 'AUCTION_HOUSE_CLOSED' then
            -- A read cut short is thrown away (its lowest prices would be wrong); the 15-minute wait still runs.
            if read then stop('Auction house closed before the read finished; prices unchanged.') end
            listings, searched, searchingFor = nil, nil, nil
            events:SetScript('OnUpdate', nil)
        elseif event == 'REPLICATE_ITEM_LIST_UPDATE' then
            houseArrived()
        elseif event == 'ITEM_SEARCH_RESULTS_UPDATED' then
            itemShowed(arg)
        elseif event == 'COMMODITY_SEARCH_RESULTS_UPDATED' then
            if num(arg) then commodityShowed(arg) end
        elseif event == 'AUCTION_HOUSE_BROWSE_RESULTS_UPDATED' then
            browseShowed()
        end
    end)
end
