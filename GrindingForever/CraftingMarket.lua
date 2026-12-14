-- Worth buying list, Auction list and the products to keep (crafting plan ticket 08, owner 2026-12-08).
-- * Worth buying (shown only while the Auction House is open): Vendor flips under "Turns a profit", then reagents
--   for recipes that make something really useful. A Vendor flip (vendor-flips 02, owner 2026-12-12; GLOSSARY.md):
--   a raw flip is any item listed (last "Scan auction house" read) with a buyout strictly under what a vendor pays
--   for the stack, greys too, bids never, no cut or deposit; one row per item, its listings' gains added up, gone
--   once its search shows none under the vendor price. A crafted flip is a known recipe whose missing reagents cost
--   no more than a vendor pays for the craft when it still gives a skill-up ("breaks even + skill-up"), at least 1c
--   less otherwise; a loss never. Raw and crafted flips sort together, the biggest gain in coin first. GF never buys.
--   Useful reagents: a gear upgrade first, a bag bigger than one worn, then
--   leveling consumables up to about 2 levels' worth from the best recipe known: stat buffs (food, potions and
--   weapon oils whose Use line gives a stat, health, HP5, a resistance or a Protection potion's absorb; no oils for
--   warriors and rogues, ticket 22), healing and mana potions, bandages only for a class that can't heal itself; no armor
--   kits or weapon stones (ticket 19, owner 2026-12-10). Never for skill-ups alone. A crafted flip's cost is what
--   buying its missing reagents costs now (ticket 18, owner 2026-12-10): what the bags and bank hold costs
--   nothing, vendor goods at the vendor, the rest at an auction price seen in the last 14 days; the product's auction
--   price never counts, an unknown price never counts. One row per auction house reagent, its crafts beneath it.
--   On the Leveling journey only crafts that still give skill-ups count as a profit; Completionist counts every
--   craft (ticket 21). Useful rows are the same on both.
-- * Products: crafted items in the bags are kept (upgrades, bags for a free slot, about 2 levels' worth of
--   consumables, best first) or go on the Hub's sell errand, or on the Auction list when the auction price less the
--   cut beats the vendor by at least 10% (a thinner gain isn't worth the deposit and the wait; ticket 14) and the
--   whole stack gains at least 50s over the vendor ("50s gain or don't bother", owner; ticket 20). A food,
--   bandage or potion the character can use now is never vendored: past about 2 levels' worth it goes on the
--   Auction list when worth it, else stays in the bags as "extra" (ticket 16, owner 2026-12-10). The one exception:
--   a class that heals itself sells its bandages (ticket 19).
--   Reagents any of the character's path steps still need are never sold, even while capped.
-- Pure planning first (no game calls); the Auction House panel at the end reads the game through Main.lua's state.
local _, ns = ...
local M = {}
ns.CraftingMarket = M

local floor, ceil, max, min, format, concat, sort = math.floor, math.ceil, math.max, math.min, string.format, table.concat, table.sort
local NONE = {}
M.FRESH_DAYS, M.CUT, M.PROFIT = 14, 0.95, 1.10
M.AUCTION_MIN = 5000 -- copper: the least a stack must gain over the vendor to be worth posting (ticket 20)
-- About 2 levels' worth of each leveling consumable (owner, 2026-12-08). Ammo only for hunters.
M.KEEP = {food = 20, bandage = 20, healpotion = 6, potion = 4, oil = 4, ammo = 1000}
local KIND_WORD = {food = 'food', bandage = 'bandages', healpotion = 'potions', potion = 'potions', oil = 'oils', ammo = 'ammo'}
-- Classes that heal themselves: bandages are pointless to them (owner, 2026-12-10; ticket 19). They buy none, and
-- the ones in their bags are sold.
local SELF_HEAL = {DRUID = true, PALADIN = true, SHAMAN = true, PRIEST = true}
-- "Useful to me boils down to statistical buffs" (owner, ticket 19): a food or other potion is suggested only when
-- its Use line (state.useText, the game's tooltip) gives a stat. Health counts, "even if it's HP5", and so do
-- resistances and weapon oils (owner, 2026-12-11); a food's "Restores 552 health over 21 sec" is healing, not a
-- buff. No line read yet: not a stat buff.
local STAT_WORDS = {'strength', 'agility', 'stamina', 'intellect', 'spirit', 'armor', 'attack power', 'spell damage',
    'damage done', 'healing done', 'critical', 'mana per 5', 'maximum health', 'health every 5',
    'health per 5', 'resistance'}
-- Wordings that need a pattern: a mana oil's "restores 8 mana to the caster every 5 seconds", and a Protection
-- potion's "Absorbs 675 to 1125 fire damage" (owner, 2026-12-12: "yes prot pots"; ticket 22).
local STAT_PATTERNS = {'mana[%a ]* every 5', 'absorbs [%d,]+ to [%d,]+ %a+ damage', 'absorbs [%d,]+ %a+ damage'}
local STAT_BUFF_KIND = {food = true, potion = true, oil = true}
local function statBuff(state, item)
    local text = state.useText and state.useText(item)
    if type(text) ~= 'string' then return false end
    text = text:lower()
    for _, word in ipairs(STAT_WORDS) do if text:find(word, 1, true) then return true end end
    for _, pattern in ipairs(STAT_PATTERNS) do if text:find(pattern) then return true end end
    return false
end
-- Healing and mana potions (Alchemy and Forever's First Aid potions), with their required levels (classic item
-- facts; the healing ones match the client data in ProfessionPathFacts). Known even before the game loads the item,
-- so the best potion for the character's level never waits on it (ticket 23).
local HEAL_MANA = {[118] = 1, [858] = 3, [929] = 12, [1710] = 21, [3928] = 35, [13446] = 45,
    [2455] = 5, [3385] = 14, [3827] = 22, [6149] = 31, [13443] = 41, [13444] = 49}
-- The mana potions among them (Minor to Major), and the classes with no mana to restore.
local MANA = {[2455] = true, [3385] = true, [3827] = true, [6149] = true, [13443] = true, [13444] = true}
local NO_MANA = {WARRIOR = true, ROGUE = true}
-- Ordinary crafted bags and their slots (classic facts). Soul, herb, enchanting, ammo and reagent bags are not here:
-- they can't take most items.
M.BAGS = {[4238] = 6, [5762] = 6, [5081] = 6, [4240] = 8, [4241] = 8, [4245] = 10, [5763] = 10, [5764] = 12,
    [5765] = 12, [10050] = 12, [10051] = 12, [14046] = 14, [14155] = 16, [14156] = 18}
local NOT_KEPT = {[6452] = true} -- Anti-Venom: a cure, not a leveling consumable

local function num(v) if type(v) == 'number' and v == v and v > -math.huge and v < math.huge then return v end end

-- ---------------------------------------------------------------- prices
-- "9c", "1s 20c", "2g 5s".
function M.Coin(copper)
    copper = floor((num(copper) or 0) + 0.5)
    local g, s, c = floor(copper / 10000), floor(copper / 100) % 100, copper % 100
    local parts = {}
    if g > 0 then parts[#parts + 1] = g .. 'g' end
    if s > 0 then parts[#parts + 1] = s .. 's' end
    if c > 0 or #parts == 0 then parts[#parts + 1] = c .. 'c' end
    return concat(parts, ' ')
end
-- The auction price seen in the last 14 days, or nil. state.auction: {[item] = {p, t}} with state.now, or a
-- function(item) returning the price and its age in days (an unknown age counts as fresh: another addon's price).
function M.AuctionPrice(state, item)
    local a = state and state.auction
    if type(a) == 'function' then
        local p, age = a(item)
        p = num(p)
        if p and p > 0 and not (num(age) and age > M.FRESH_DAYS) then return p end
        return nil
    end
    local seen = type(a) == 'table' and a[item]
    local p = type(seen) == 'table' and num(seen.p)
    if not p or p <= 0 then return nil end
    local now, t = num(state.now), num(seen.t)
    if now and (not t or now - t > M.FRESH_DAYS * 86400) then return nil end
    return p
end
local function vendorSell(state, item)
    local v = state.vendorSell and num(state.vendorSell(item))
    return v and v > 0 and v or nil
end
-- A reagent's unit cost and whether a vendor sells it: the vendor price when a vendor sells it (state.vendorBuy
-- returns the price, and true for an item vendors sell even when its price is unknown), else the fresh auction price.
-- Unknown: nil. A vendor good with no known price stays a vendor buy: it is never priced at the auction house.
local function unitCost(state, item)
    local v, vendorGood
    if state.vendorBuy then v, vendorGood = state.vendorBuy(item) end
    v = num(v)
    if v and v > 0 then return v, true end
    if vendorGood then return nil, true end
    return M.AuctionPrice(state, item), false
end
-- How many the bags and bank hold: state.owned(item) when given (bags and bank), else state.bags.
local function owned(state, item)
    local n = state.owned and num(state.owned(item))
    if n then return n end
    return num((state.bags or NONE)[item]) or 0
end

-- ---------------------------------------------------------------- facts about items
local function leveling() return ns.ProfessionLevelingData or NONE end
local function session() return ns.CraftingSession or NONE end
local function reagentsOf(id, state)
    local CS = session()
    return CS.Reagents and CS.Reagents(id, state) or nil
end
-- Every item a path step from the character's skill onward still needs, for every crafting profession it has.
function M.PathNeeds(state)
    local out = {}
    for profession, skill in pairs(state and state.skills or NONE) do
        local rank = type(skill) == 'table' and num(skill.rank)
        if rank then
            for _, band in ipairs(leveling().Crafts and leveling().Crafts[profession] or NONE) do
                if rank < band[1] then
                    for i = 2, #band do
                        for item in pairs(reagentsOf(band[i], state) or NONE) do out[item] = true end
                    end
                end
            end
        end
    end
    return out
end
-- What the character can make: known recipes (state.recipes) plus its professions' path products.
local function producers(state)
    local out = {}
    for _, r in ipairs(state.recipes or NONE) do
        if r.product then out[r.product] = out[r.product] or r.profession or true end
    end
    local CS = session()
    for profession in pairs(state.skills or NONE) do
        for _, band in ipairs(leveling().Crafts and leveling().Crafts[profession] or NONE) do
            for i = 2, #band do
                local item = CS.Product and CS.Product(band[i])
                if item and not out[item] then out[item] = profession end
            end
        end
    end
    local pace = ns.ProfessionPathFacts and ns.ProfessionPathFacts.Pace or NONE
    for profession, p in pairs(pace) do
        if state.skills and state.skills[profession] then
            for _, row in ipairs(p.products or NONE) do if not out[row[2]] then out[row[2]] = profession end end
        end
    end
    return out
end
M.Producers = producers
-- An item's kind: food, bandage, healpotion, potion, oil, ammo, bag, gear, or nil. state.info(item) gives
-- {class = item class ID, minLevel}; `profession` is who makes it.
function M.Kind(state, item, profession)
    if NOT_KEPT[item] then return nil end
    if HEAL_MANA[item] then return 'healpotion' end
    if M.BAGS[item] then return 'bag' end
    local info = state.info and state.info(item) or NONE
    local class = num(info.class)
    if class == 6 then return 'ammo' end
    if class == 2 or class == 4 then return 'gear' end
    if class == 0 then
        if profession == 'Cooking' then return 'food' end
        if profession == 'First Aid' then return 'bandage' end
        if profession == 'Alchemy' then return 'potion' end
        if profession == 'Enchanting' then return 'oil' end -- wizard and mana oils (owner, 2026-12-11)
    end
    return nil
end
-- GF's own facts for when the game hasn't loaded an item yet (ticket 23: a Healing Potion never seen read as level 0,
-- so Lesser won): a product's required level from the path facts (food, bandages, Forever's First Aid potions), and
-- the skill a recipe is learned at from the trainer facts.
local factLevel, factSkill
local function readFacts()
    if factLevel then return end
    factLevel, factSkill = {}, {}
    for item, lv in pairs(HEAL_MANA) do factLevel[item] = lv end
    local F = ns.ProfessionPathFacts or NONE
    for _, p in pairs(F.Pace or NONE) do
        for _, row in ipairs(p.products or NONE) do
            if num(row[2]) and num(row[3]) then factLevel[row[2]] = row[3] end
            if num(row[1]) and num(row[4]) then factSkill[row[1]] = row[4] end
        end
    end
    for id, t in pairs(F.Teach or NONE) do
        if type(t) == 'table' and num(t[3]) and not factSkill[id] then factSkill[id] = t[3] end
    end
end
-- An item's required level: the game's, else GF's facts, else nil (not known).
local function knownLevel(state, item)
    local info = state.info and state.info(item) or NONE
    local lv = num(info.minLevel)
    if lv then return lv end
    readFacts()
    return factLevel[item]
end
local function minLevel(state, item) return knownLevel(state, item) or 0 end
-- The skill a recipe is learned at: GF's trainer facts, else its orange band in GF's colour data, 0 when unknown.
local function recipeSkill(r)
    readFacts()
    local sk = num(factSkill[r.id])
    if sk then return sk end
    local P = ns.ProfessionProgression
    local bands = P and P.Thresholds and P.Thresholds(r)
    return type(bands) == 'table' and num(bands.orange) or 0
end
local function target(state, kind)
    if kind == 'ammo' and state.class ~= 'HUNTER' then return 0 end
    if kind == 'bandage' and SELF_HEAL[state.class] then return 0 end
    -- Wizard and mana oils feed spells and mana: none for a class without mana, even with Enchanting (owner,
    -- 2026-12-12; ticket 22). Their oils in the bags are sold like a warrior's mana potions.
    if kind == 'oil' and NO_MANA[state.class] then return 0 end
    return M.KEEP[kind] or 0
end
-- The character can use an item of this kind now: its level, a class with mana for mana potions, no bandages for a
-- self-healer (ticket 19).
local function classCan(state, item, kind)
    return target(state, kind) > 0 and not (MANA[item] and NO_MANA[state.class])
end
local function usable(state, item, kind, level)
    return classCan(state, item, kind) and minLevel(state, item) <= level
end
-- What Worth buying keeps a stock of: usable, and food or other potions only when they give a stat (ticket 19).
local function worthStocking(state, item, kind, level)
    return usable(state, item, kind, level) and (not STAT_BUFF_KIND[kind] or statBuff(state, item))
end
-- Healing and mana potions share a kind and a keep of 6 but are stocked apart: a caster wants both (ticket 19 Q1).
local function shelf(kind, item)
    return kind == 'healpotion' and MANA[item] and 'manapotion' or kind
end
-- Upgrade check: state.upgrade(item) returns false/nil, true, or the gain as a fraction (0.18 = +18%).
local function upgrade(state, item)
    local u = state.upgrade and state.upgrade(item)
    if u == true or (num(u) and u > 0) then return true, num(u) end
    return false
end
-- Equipped ordinary bag slots: state.bagSlots = {size, ...} for the four bag slots (0 = empty; a special bag counts
-- as huge so it is never replaced). How many slots a bag of `size` would improve, after the bags already counted.
local function slotsBeaten(state, size, taken)
    local n = 0
    for i, s in ipairs(state.bagSlots or NONE) do
        if not taken[i] and (num(s) or 0) < size then n = n + 1 end
    end
    return n
end
local function takeSlot(state, size, taken)
    local best, bestSize
    for i, s in ipairs(state.bagSlots or NONE) do
        s = num(s) or 0
        if not taken[i] and s < size and (not bestSize or s < bestSize) then best, bestSize = i, s end
    end
    if best then taken[best] = true; return true end
    return false
end

-- ---------------------------------------------------------------- products
-- The crafted items in the bags, sorted into keep, sell (vendor), auction and held (path reagents, never sold).
-- state: level, class, skills, recipes, bags {[item] = count}, info, upgrade, bagSlots, auction/now, vendorSell.
function M.Products(state)
    local out = {keep = {}, sell = {}, auction = {}, held = {}}
    if type(state) ~= 'table' then return out end
    local makers, needs, level = producers(state), M.PathNeeds(state), num(state.level) or 1
    local items = {}
    for item, count in pairs(state.bags or NONE) do
        if makers[item] and (num(count) or 0) > 0 then items[#items + 1] = item end
    end
    sort(items)
    local left, kinds, bags, consumableKind, keptEntry = {}, {}, {}, {}, {}
    for _, item in ipairs(items) do
        local count = state.bags[item]
        if needs[item] then
            out.held[#out.held + 1] = {item = item, count = count}
        else
            left[item] = count
            local profession = makers[item] ~= true and makers[item] or nil
            local kind = M.Kind(state, item, profession)
            if kind == 'gear' then
                if upgrade(state, item) then
                    out.keep[#out.keep + 1] = {item = item, count = 1, why = 'upgrade'}
                    left[item] = count - 1
                end
            elseif kind == 'bag' then
                bags[#bags + 1] = item
            elseif kind then
                consumableKind[item] = kind
                kinds[kind] = kinds[kind] or {}
                local list = kinds[kind]
                list[#list + 1] = item
            end
        end
    end
    -- Bags: the biggest first, one per bag slot it improves.
    sort(bags, function(a, b) return M.BAGS[a] > M.BAGS[b] or M.BAGS[a] == M.BAGS[b] and a < b end)
    local taken = {}
    for _, item in ipairs(bags) do
        local kept = 0
        while left[item] > 0 and takeSlot(state, M.BAGS[item], taken) do left[item], kept = left[item] - 1, kept + 1 end
        if kept > 0 then out.keep[#out.keep + 1] = {item = item, count = kept, why = 'bag'} end
    end
    -- Consumables: the best usable first, up to about 2 levels' worth; ones usable within 2 levels are kept too.
    local kindNames = {}
    for kind in pairs(kinds) do kindNames[#kindNames + 1] = kind end
    sort(kindNames)
    for _, kind in ipairs(kindNames) do
        local list = kinds[kind]
        sort(list, function(a, b)
            local la, lb = minLevel(state, a), minLevel(state, b)
            if la ~= lb then return la > lb end
            return a > b
        end)
        local room = target(state, kind)
        for _, item in ipairs(list) do
            local lv = minLevel(state, item)
            local kept
            -- Kept for later only when this class can ever use it (ticket 22 review: a warrior's oil or mana potion
            -- 1-2 levels up is sold, not kept).
            if lv > level then kept = lv <= level + 2 and classCan(state, item, kind) and left[item] or 0
            else kept = min(left[item], room); room = room - kept end
            if kept > 0 then
                keptEntry[item] = {item = item, count = kept, why = kind}
                out.keep[#out.keep + 1] = keptEntry[item]
                left[item] = left[item] - kept
            end
        end
    end
    -- The rest: the auction house when its price less the cut beats the vendor by 10% (ticket 14) and the stack gains
    -- at least 50s over the vendor (ticket 20), else the vendor.
    -- A consumable the character can use now is never vendored: it stays in the bags, its keep entry counting the
    -- extra (ticket 16, owner chose A: on Forever every cooked food is Well Fed buff food). Ammo keeps its own cap of
    -- 1000 (ticket 08); a class with no mana can't use mana potions.
    for _, item in ipairs(items) do
        local n = left[item]
        if n and n > 0 then
            local ah, vendor = M.AuctionPrice(state, item), vendorSell(state, item)
            local kind = consumableKind[item]
            local canUse = kind and kind ~= 'ammo' and usable(state, item, kind, level)
            local gain = ah and n * (ah * M.CUT - (vendor or 0)) -- the whole stack over the vendor, after the cut
            if ah and (not vendor or ah * M.CUT >= vendor * M.PROFIT) and gain >= M.AUCTION_MIN then
                out.auction[#out.auction + 1] = {item = item, count = n, price = ah, vendor = vendor}
            elseif canUse then
                local entry = keptEntry[item]
                if not entry then
                    entry = {item = item, count = 0, why = kind}
                    out.keep[#out.keep + 1] = entry
                end
                entry.count, entry.extra = entry.count + n, n
            elseif vendor then
                out.sell[#out.sell + 1] = {item = item, count = n, price = vendor}
            end
        end
    end
    return out
end

-- ---------------------------------------------------------------- the Worth buying list
-- A leveling player won't stop to make crafts that teach nothing, so on Leveling "Turns a profit" keeps only crafts
-- that still give skill-ups, by the colour the profession plan uses; no colour known counts as none (ticket 21, owner).
local SKILL_UP = {orange = true, yellow = true, green = true}
-- Is candidate a ({r, level, skill}) a better recipe for a shelf than b? The highest required level, then the most
-- skill to learn (bandages have no required level: Heavy Wool before Linen), then the cheapest. A required level
-- nobody knows yet never decides: the skill does (ticket 23).
local function beats(a, b, cost)
    if a.level and b.level and a.level ~= b.level then return a.level > b.level end
    if a.skill ~= b.skill then return a.skill > b.skill end
    return (cost(a.r) or math.huge) < (cost(b.r) or math.huge)
end
local function completionist(state) return state.journey == 'Completionist' end
local function givesSkillUp(standing, state, r)
    local s = standing(r, state)
    return type(s) == 'table' and SKILL_UP[s.kind] == true
end
-- Raw vendor flips (vendor-flips 02, owner 2026-12-12) from the last auction read's buyout listings (state.listings
-- {{item, count, buyout}}; nil before a read and while GF steps aside for Auctionator or TSM). No cut or deposit:
-- nothing is posted, the vendor buys it. One entry per item, its listings' gains added up.
-- The read's listings never change once it is done, but the panel redraws every second something changes: the
-- entries are worked out once per read, not once per redraw.
local flipCache = setmetatable({}, {__mode = 'k'})
local function flipsOfRead(state)
    local listings = state.listings
    local cached = flipCache[listings]
    if cached then return cached end
    local out, byItem, vendorOf = {}, {}, {}
    for _, l in ipairs(listings) do
        local item, count, buyout = num(l.item), num(l.count), num(l.buyout)
        if item and count and buyout and buyout > 0 then
            if vendorOf[item] == nil then vendorOf[item] = vendorSell(state, item) or false end
            local vendorUnit = vendorOf[item]
            if vendorUnit and buyout < vendorUnit * count then
                local e = byItem[item]
                if not e then
                    e = {reason = 'flip', item = item, vendorUnit = vendorUnit, count = 0, cost = 0, value = 0, gain = 0}
                    byItem[item] = e
                    out[#out + 1] = e
                end
                e.count, e.cost, e.value = e.count + count, e.cost + buyout, e.value + vendorUnit * count
                e.gain = e.value - e.cost
            end
        end
    end
    flipCache[listings] = out
    return out
end
-- Clicking a row searches the item; GF never buys (the player does, with the auction house's own button). Once that
-- search shows no listing under the vendor price the row drops off. state.searched(item): the lowest unit price the
-- latest search since the read showed, false for none, nil when not searched.
local function rawFlips(state)
    if type(state.listings) ~= 'table' then return {} end
    local out = {}
    for _, e in ipairs(flipsOfRead(state)) do
        local low = state.searched and state.searched(e.item)
        if low == nil or (low and low < e.vendorUnit) then out[#out + 1] = e end
    end
    return out
end
-- Entries, profit first (biggest profit first), then useful ones (upgrades, bags, consumables): one per reagent the
-- auction house sells, with how many to buy. Recipes come from state.recipes {id, product, output, reagents,
-- profession}; vendor reagents are counted in the cost but not listed.
function M.WorthBuying(state)
    local profit, useful = {}, {}
    if type(state) ~= 'table' then return {} end
    local bags, level = state.bags or NONE, num(state.level) or 1
    local function cost(r)
        local total, ah = 0, {}
        for item, n in pairs(r.reagents or NONE) do
            local unit, vendor = unitCost(state, item)
            if not vendor then ah[#ah + 1] = item end
            if not unit then total = nil elseif total then total = total + unit * n end
        end
        sort(ah)
        return total, ah
    end
    local recipes = {}
    for _, r in ipairs(state.recipes or NONE) do
        if r.product and type(r.reagents) == 'table' and next(r.reagents) then recipes[#recipes + 1] = r end
    end
    sort(recipes, function(a, b) return (a.id or 0) < (b.id or 0) end)
    -- Profit (ticket 18, owner 2026-12-10): only when a vendor pays more for one craft than the player must pay now.
    -- What the bags and bank hold costs nothing; the rest is bought (vendor supplies at the vendor, else the auction
    -- house). The product's auction price never counts. One entry per auction house reagent to buy, with every
    -- profitable craft it feeds beneath it, best gain first.
    local byReagent = {}
    local P = ns.ProfessionProgression
    -- A craft that still gives a skill-up is a flip when it breaks even; any other needs a gain of 1c or more, and a
    -- loss never counts (vendor-flips 02, owner 2026-12-12). Leveling keeps only the skill-up crafts (ticket 21).
    local standing = P and P.Standing
    local skillUpsOnly = not completionist(state) and standing
    for _, r in ipairs(recipes) do
        local skillUp = standing and givesSkillUp(standing, state, r) or false
        local sell = (not skillUpsOnly or skillUp) and vendorSell(state, r.product) or nil
        local value = sell and sell * (num(r.output) or 1)
        local toBuy, total = {}, value and 0
        for item, n in pairs(r.reagents) do
            local need = n - owned(state, item)
            if need > 0 and total then
                local unit, vendor = unitCost(state, item)
                if not unit then total = nil
                else
                    total = total + unit * need
                    if not vendor then toBuy[#toBuy + 1] = item end
                end
            end
        end
        if total and #toBuy > 0 and value - total >= (skillUp and 0 or 1) then
            for _, item in ipairs(toBuy) do
                local e = byReagent[item]
                if not e then
                    e = {reason = 'profit', item = item, price = M.AuctionPrice(state, item), crafts = {}, gain = 0}
                    byReagent[item] = e
                    profit[#profit + 1] = e
                end
                e.crafts[#e.crafts + 1] = {recipe = r.id, product = r.product, buy = r.reagents[item] - owned(state, item),
                    value = value, cost = total, gain = value - total, skillUp = skillUp}
                e.gain = max(e.gain, value - total)
            end
        end
    end
    for _, e in ipairs(profit) do
        sort(e.crafts, function(a, b)
            if a.gain ~= b.gain then return a.gain > b.gain end
            return (a.recipe or 0) < (b.recipe or 0)
        end)
    end
    -- Raw and crafted flips together under "Turns a profit", the biggest gain in coin first.
    for _, e in ipairs(rawFlips(state)) do profit[#profit + 1] = e end
    sort(profit, function(a, b)
        if a.gain ~= b.gain then return a.gain > b.gain end
        if a.item ~= b.item then return a.item < b.item end
        return a.reason == 'flip' and b.reason ~= 'flip'
    end)
    -- Useful: how many crafts each recipe is worth, then the reagents beyond what the bags and bank hold.
    local function addUseful(r, crafts, why, extra)
        if crafts <= 0 then return end
        local _, ah = cost(r)
        for _, item in ipairs(ah) do
            local need = crafts * (r.reagents[item] or 0) - owned(state, item)
            if need > 0 then
                local e = {reason = why, item = item, count = need, price = M.AuctionPrice(state, item), recipe = r.id,
                    product = r.product, crafts = crafts}
                for k, v in pairs(extra or NONE) do e[k] = v end
                useful[#useful + 1] = e
            end
        end
    end
    local makers = producers(state)
    local taken = {}
    for item in pairs(bags) do
        if M.BAGS[item] then for _ = 1, num(bags[item]) or 0 do takeSlot(state, M.BAGS[item], taken) end end
    end
    local best = {}
    for _, r in ipairs(recipes) do
        local profession = r.profession or (makers[r.product] ~= true and makers[r.product]) or nil
        local kind = M.Kind(state, r.product, profession)
        if kind == 'gear' then
            local yes, gain = upgrade(state, r.product)
            if yes and (num(bags[r.product]) or 0) == 0 and minLevel(state, r.product) <= level then
                addUseful(r, 1, 'upgrade', {gain = gain})
            end
        elseif kind == 'bag' then
            local free = slotsBeaten(state, M.BAGS[r.product], taken)
            if free > 0 then addUseful(r, free, 'bag', {free = free}) end
        elseif kind and worthStocking(state, r.product, kind, level) then
            -- The best known recipe for the character's level (beats, above).
            local key = shelf(kind, r.product)
            local b = best[key]
            local c = {r = r, kind = kind, level = knownLevel(state, r.product), skill = recipeSkill(r)}
            if not b or beats(c, b, cost) then best[key] = c
            end
        end
    end
    local shelves = {}
    for key in pairs(best) do shelves[#shelves + 1] = key end
    sort(shelves)
    for _, key in ipairs(shelves) do
        local kind, r = best[key].kind, best[key].r
        -- "You have N" counts what the character would stock: plain food is not stat food, a warrior's mana potions
        -- are not healing potions.
        local have = 0
        for item, n in pairs(bags) do
            local profession = makers[item] ~= true and makers[item] or nil
            local k = M.Kind(state, item, profession)
            if k and shelf(k, item) == key and worthStocking(state, item, k, level) then have = have + (num(n) or 0) end
        end
        local want = target(state, kind) - have
        if want > 0 then
            addUseful(r, ceil(want / (num(r.output) or 1)), 'consumable', {kind = kind, keep = target(state, kind), have = have})
        end
    end
    local out = {}
    for _, e in ipairs(profit) do out[#out + 1] = e end
    for _, e in ipairs(useful) do out[#out + 1] = e end
    return out
end

-- ---------------------------------------------------------------- text
local UNCOUNTED = {Cloth = true, Meat = true, Thread = true, Flux = true, Salt = true, Leather = true, Silk = true}
local function plural(name, n)
    if n == 1 then return name end
    local head, rest = name:match('^(.-)( of .+)$') -- Bolt of Woolen Cloth: Bolts of Woolen Cloth
    if head and head ~= '' then return plural(head, n) .. rest end
    local last = name:match('(%a+)$') or ''
    if UNCOUNTED[last] or name:sub(-1) == 's' then return name end
    return name .. 's'
end
M.Plural = plural
-- One Worth buying entry as the panel shows it: {title, price, lines}.
function M.WorthText(e, name)
    local product = e.product and name(e.product)
    local price = e.price and (M.Coin(e.price) .. ' each') or 'no recent price'
    local line
    if e.reason == 'flip' then
        return {title = format('%s \195\151%d', name(e.item), e.count), lines = {format('Buy for %s, a vendor pays %s: %s gain',
            M.Coin(e.cost), M.Coin(e.value), M.Coin(e.gain))}}
    elseif e.reason == 'profit' then
        local lines = {}
        for _, c in ipairs(e.crafts) do
            lines[#lines + 1] = format('%d for %s: vendor pays %s, buying costs %s: %s', c.buy, name(c.product),
                M.Coin(c.value), M.Coin(c.cost), c.gain < 1 and 'breaks even + skill-up' or (M.Coin(c.gain) .. ' gain'))
        end
        return {title = name(e.item), price = price, lines = lines}
    elseif e.reason == 'upgrade' then
        line = format('%d for %s: upgrade', e.count, product)
            .. (e.gain and format(', +%d%% over what you wear', floor(e.gain * 100 + 0.5)) or '')
    elseif e.reason == 'bag' then
        line = format('%d for %s: a bag, %d bag %s free', e.count, product, e.free, e.free == 1 and 'slot' or 'slots')
    else
        line = format("%d for %s: %d is about 2 levels' worth, you have %d", e.count, plural(product, e.crafts),
            e.keep, e.have)
    end
    return {title = name(e.item), price = price, lines = {line}}
end
local KEPT_NAMES_SHOWN = 3 -- the sell row's kept line names this many items, then "+N more"
-- The Hub's sell errand row, or nil when nothing crafted is for the vendor. The first line is the sale, as a
-- sentence; what GF keeps goes on its own line so it can't be read as part of the sale (ticket 15).
function M.SellRow(products, name, townKey)
    if not products or #products.sell == 0 then return nil end
    local total, worth, parts = 0, 0, {}
    for _, s in ipairs(products.sell) do
        total, worth = total + s.count, worth + s.count * s.price
        parts[#parts + 1] = format('%d %s', s.count, plural(name(s.item), s.count))
    end
    local lines = {format('Sell to a vendor: %s (about %s).', concat(parts, ', '), M.Coin(worth))}
    local kept = {}
    for i, k in ipairs(products.keep) do
        if i > KEPT_NAMES_SHOWN then
            kept[#kept + 1] = format('+%d more', #products.keep - KEPT_NAMES_SHOWN)
            break
        end
        kept[#kept + 1] = k.why == 'upgrade' and (name(k.item) .. ' (upgrade)')
            or k.count == 1 and name(k.item) or format('%d %s', k.count, plural(name(k.item), k.count))
    end
    if #kept > 0 then lines[#lines + 1] = 'Keeping (not for sale): ' .. concat(kept, ', ') end
    local posted = {}
    for _, a in ipairs(products.auction) do posted[#posted + 1] = format('%d %s', a.count, name(a.item)) end
    if #posted > 0 then lines[#lines + 1] = 'For the Auction House: ' .. concat(posted, ', ') end
    local detail = concat(lines, '\n')
    return {id = 'gf-craft:sell', kind = 'sell', hubErrand = true, craftSession = 'sell', profession = 'sell',
        category = 'Crafting', townKey = townKey, title = format('Sell %d crafted %s', total, total == 1 and 'item' or 'items'),
        detail = detail, body = detail, craftSell = true}
end
-- The Auction House panel's two lists as text: {worth = {{title, price, lines, item}}, auction = {...}, held = line,
-- foot = the Worth buying footnote (it says when only skill-up crafts are shown)}.
function M.Lists(state, name)
    local worth, auction = {}, {}
    for _, e in ipairs(M.WorthBuying(state)) do
        local t = M.WorthText(e, name)
        t.item, t.reason = e.item, e.reason
        worth[#worth + 1] = t
    end
    local products = M.Products(state)
    for _, a in ipairs(products.auction) do
        auction[#auction + 1] = {item = a.item, title = format('%s \195\151%d', name(a.item), a.count),
            price = 'about ' .. M.Coin(a.price), lines = {'each \194\183 ' .. (a.vendor and ('a vendor pays ' .. M.Coin(a.vendor)) or 'a vendor won\'t buy it')}}
    end
    local held
    if #products.held > 0 then
        local parts = {}
        for _, h in ipairs(products.held) do parts[#parts + 1] = format('%d %s', h.count, plural(name(h.item), h.count)) end
        held = 'Not for sale: ' .. concat(parts, ', ') .. ' (your profession paths still need them).'
    end
    local foot = 'Prices from the last 14 days. '
        .. (completionist(state) and 'Nothing here is only for skill-ups. '
            or 'Turns a profit lists only crafts that still give you skill-ups. ')
        .. 'Click a row to search for it.'
    return {worth = worth, auction = auction, held = held, foot = foot}
end

-- ---------------------------------------------------------------- the Auction House panel
-- Beside the Auction House window, only while it is open. Main.lua sets M.State (a function returning the state
-- above) and M.Name (item names). Hide closes it until the next visit; clicking a row searches for that item.
local panel
local W, PAD, PRICE_W, HIDE_W = 300, 7, 90, 56
M.PANEL_WIDTH = W
-- Dark ink on the parchment, 13 and up, so it reads at the default size (owner, ticket 14).
local INK, MUTED = {0.16, 0.09, 0.035}, {0.26, 0.16, 0.07}
-- BaseParchment.tga is 2048 square with the paper in its top-left 1254 pixels; its torn edges are see-through, so
-- the panel draws the solid middle (pixels 80 to 1180) and no text sits on the game world.
local PAPER_IN, PAPER_OUT = 80 / 2048, 1180 / 2048
local MEDIA = 'Interface\\AddOns\\GrindingForever\\Media\\'
local function fontString(parent, size, color)
    local f = parent:CreateFontString(nil, 'OVERLAY')
    f:SetFont(MEDIA .. 'Naowh.ttf', size, '')
    f:SetTextColor(color[1], color[2], color[3])
    f:SetJustifyH('LEFT')
    if f.SetShadowOffset then f:SetShadowOffset(0, 0) end
    return f
end
local function search(item)
    local name = M.Name and M.Name(item)
    local box = AuctionHouseFrame and AuctionHouseFrame.SearchBar and AuctionHouseFrame.SearchBar.SearchBox
    if type(name) ~= 'string' or not box then return end
    box:SetText(name)
    -- The name search's results tell AuctionPrices whether this item is still listed (a flip row drops off when not).
    local AP = ns.AuctionPrices
    if AP and AP.SearchingFor then AP.SearchingFor(item) end
    local bar = AuctionHouseFrame.SearchBar
    if bar.StartSearch then pcall(bar.StartSearch, bar) end
end
-- Items the game hasn't loaded have no required level or Use line yet, so the best recipe can't be told (ticket 23).
-- Ask the game to load every known recipe's product; GET_ITEM_INFO_RECEIVED then redraws the panel.
-- An item asked for stays asked for: one that fails to load is not asked for again.
local requested = {}
local function askToLoad(state)
    local api = C_Item
    if type(api) ~= 'table' or type(api.RequestLoadItemDataByID) ~= 'function' then return end
    local isCached = api.IsItemDataCachedByID
    for _, r in ipairs(state.recipes or NONE) do
        local item = num(r.product)
        if item and not requested[item] then
            local ok, cached = false, false
            if isCached then ok, cached = pcall(isCached, item) end
            if not (ok and cached) then
                requested[item] = true
                pcall(api.RequestLoadItemDataByID, item)
            end
        end
    end
end
-- What the lists were drawn from: GF's prices, and what auction searches showed (a flip row drops off on a search).
local function pricesStamp()
    local AP = ns.AuctionPrices
    return (ns.QuestPlan and ns.QuestPlan.priceStamp or 0) .. ':' .. (AP and AP.SearchStamp and AP.SearchStamp() or 0)
end
local function build()
    if panel or type(CreateFrame) ~= 'function' or not AuctionHouseFrame then return panel end
    panel = CreateFrame('Frame', nil, AuctionHouseFrame)
    panel:SetWidth(W)
    panel:SetPoint('TOPLEFT', AuctionHouseFrame, 'TOPRIGHT', 4, 0)
    local paper = panel:CreateTexture(nil, 'BACKGROUND')
    paper:SetAllPoints()
    paper:SetTexture(MEDIA .. 'BaseParchment')
    paper:SetTexCoord(PAPER_IN, PAPER_OUT, PAPER_IN, PAPER_OUT)
    panel.lines = {}
    local hide = CreateFrame('Button', nil, panel, 'UIPanelButtonTemplate')
    hide:SetSize(48, 18)
    hide:SetText('Hide')
    hide:SetScript('OnClick', function() panel.hidden = true; panel:Hide() end)
    panel.hideButton = hide
    -- New prices (a scan, a search) redraw the lists.
    panel:SetScript('OnUpdate', function(_, elapsed)
        panel.wait = (panel.wait or 0) + (elapsed or 0)
        if panel.wait < 1 then return end
        panel.wait = 0
        if pricesStamp() ~= panel.stamp or panel.dirty then panel.dirty = nil; M.Refresh() end
    end)
    return panel
end
local function piece(i)
    local p = panel.lines[i]
    if not p then
        p = CreateFrame('Button', nil, panel)
        p.band = p:CreateTexture(nil, 'ARTWORK')
        p.band:SetAllPoints()
        p.title = fontString(p, 15, INK)
        p.title:SetWordWrap(true)
        p.price = fontString(p, 13, INK)
        p.price:SetJustifyH('RIGHT')
        p.price:SetWidth(PRICE_W)
        p.detail = fontString(p, 13, MUTED)
        p.detail:SetWidth(W - 2 * PAD)
        p.detail:SetWordWrap(true)
        p:SetScript('OnClick', function(self) if self.item then search(self.item) end end)
        panel.lines[i] = p
    end
    p:Show()
    return p
end
function M.Refresh()
    local hooks = ns.CraftingMarketHooks
    if hooks then M.State, M.Name = M.State or hooks.State, M.Name or hooks.Name end
    if not build() then return end
    if panel.hidden or not (AuctionHouseFrame and AuctionHouseFrame:IsShown()) or not M.State then panel:Hide(); return end
    panel.stamp = pricesStamp()
    local ok, state = pcall(M.State)
    if not ok or type(state) ~= 'table' then panel:Hide(); return end
    -- Vendor flips: the last auction read's listings and what searches showed since (AuctionPrices.lua; none before a
    -- read, or while GF steps aside for Auctionator or TSM).
    local AP = ns.AuctionPrices
    if AP and state.listings == nil then state.listings, state.searched = AP.Listings and AP.Listings(), AP.Searched end
    askToLoad(state)
    local name = M.Name or function(id) return 'Item ' .. id end
    local lists = M.Lists(state, name)
    local i, y = 0, 0
    local function add(kind, title, price, lines, item)
        i = i + 1
        local p = piece(i)
        p.item = item
        p:ClearAllPoints()
        p.title:ClearAllPoints(); p.price:ClearAllPoints(); p.detail:ClearAllPoints()
        p.title:SetText(title or '')
        p.price:SetText(price or '')
        p.detail:SetText(lines and concat(lines, '\n') or '')
        local h
        if kind == 'head' then
            p.band:SetColorTexture(0.29, 0.17, 0.08, 1)
            p.title:SetFont(MEDIA .. 'Naowh.ttf', 18, ''); p.title:SetTextColor(0.96, 0.77, 0.26)
            p.title:SetWidth(W - 2 * PAD - HIDE_W)
            p.title:SetPoint('TOPLEFT', p, 'TOPLEFT', PAD, -5)
            h = 28
        elseif kind == 'sec' then
            p.band:SetColorTexture(0.84, 0.745, 0.57, 1)
            p.title:SetFont(MEDIA .. 'Naowh.ttf', 14, ''); p.title:SetTextColor(INK[1], INK[2], INK[3])
            p.title:SetWidth(W - 2 * PAD)
            p.title:SetPoint('TOPLEFT', p, 'TOPLEFT', PAD, -5)
            h = 24
        elseif kind == 'foot' then
            p.band:SetColorTexture(0, 0, 0, 0)
            p.title:SetText('')
            p.detail:SetPoint('TOPLEFT', p, 'TOPLEFT', PAD, -2)
            h = 6 + p.detail:GetStringHeight()
        else
            p.band:SetColorTexture(0, 0, 0, 0)
            p.title:SetFont(MEDIA .. 'Naowh.ttf', 15, ''); p.title:SetTextColor(INK[1], INK[2], INK[3])
            -- The name wraps beside the price instead of running under it.
            p.title:SetWidth(W - 2 * PAD - PRICE_W - 4)
            p.title:SetPoint('TOPLEFT', p, 'TOPLEFT', PAD, -4)
            p.price:SetPoint('TOPRIGHT', p, 'TOPRIGHT', -PAD, -6)
            p.detail:SetPoint('TOPLEFT', p.title, 'BOTTOMLEFT', 0, -3)
            h = 4 + p.title:GetStringHeight() + 3 + p.detail:GetStringHeight() + 6
        end
        p:SetPoint('TOPLEFT', panel, 'TOPLEFT', 0, -y)
        p:SetSize(W, h)
        y = y + h + 2
        return p
    end
    local head = add('head', 'Worth buying')
    panel.hideButton:ClearAllPoints()
    panel.hideButton:SetPoint('TOPRIGHT', head, 'TOPRIGHT', -6, -5)
    panel.hideButton:SetFrameLevel(head:GetFrameLevel() + 2)
    local section
    for _, e in ipairs(lists.worth) do
        local want = (e.reason == 'profit' or e.reason == 'flip') and 'Turns a profit' or 'Useful to you'
        if want ~= section then section = want; add('sec', want) end
        add('row', e.title, e.price, e.lines, e.item)
    end
    if #lists.worth == 0 then add('foot', nil, nil, {'Nothing worth buying for your recipes right now.'}) end
    add('foot', nil, nil, {lists.foot})
    if #lists.auction > 0 or lists.held then
        y = y + 6
        add('head', 'Auction list')
        for _, a in ipairs(lists.auction) do add('row', a.title, a.price, a.lines, a.item) end
        if lists.held then add('foot', nil, nil, {lists.held}) end
    end
    for k = i + 1, #panel.lines do panel.lines[k]:Hide() end
    panel:SetHeight(y + 4)
    panel:Show()
end

function M.PanelShown() return panel ~= nil and panel:IsShown() == true end

local events = type(CreateFrame) == 'function' and CreateFrame('Frame')
if events then
    for _, event in ipairs({'AUCTION_HOUSE_SHOW', 'AUCTION_HOUSE_CLOSED', 'BAG_UPDATE_DELAYED', 'GET_ITEM_INFO_RECEIVED'}) do
        pcall(events.RegisterEvent, events, event)
    end
    events:SetScript('OnEvent', function(_, event, item, success)
        if event == 'GET_ITEM_INFO_RECEIVED' then
            -- Only items the panel asked for, once loaded; they come in bursts, so the panel's next tick redraws once.
            if requested[item] == true and success ~= false then
                requested[item] = 'loaded'
                if panel then panel.dirty = true end
            end
        elseif event == 'AUCTION_HOUSE_SHOW' then
            if panel then panel.hidden = nil end
            M.Refresh()
        elseif event == 'AUCTION_HOUSE_CLOSED' then
            if panel then panel.hidden = nil; panel:Hide() end
        elseif panel and panel:IsShown() then
            M.Refresh()
        end
    end)
end
