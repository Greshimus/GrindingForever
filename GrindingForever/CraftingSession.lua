-- Crafting session (crafting plan ticket 04, owner 2026-12-08): a Hub errand that uses up every reagent in the bags
-- that still gives skill-ups, in path order, with vendor reagents bought and recipes or ranks trained inline where the
-- local trainer teaches them. Offered only at a Hub or capital city with the station, vendor and trainer it needs; it
-- never sits on a Petal or Stop and never changes the ring's order (Main.lua puts its rows under "At <Hub>").
-- Pure planning here: no game calls. Main.lua's craft planner block builds the state and the town and shows the rows.
local _, ns = ...
local S = {}
ns.CraftingSession = S

local floor, max, min, format, concat = math.floor, math.max, math.min, string.format, table.concat
local NONE = {}
local CRAFTS = {'Alchemy', 'Blacksmithing', 'Cooking', 'Enchanting', 'Engineering', 'First Aid', 'Leatherworking',
    'Mining', 'Tailoring'}
S.CRAFTS = CRAFTS
local SKILL_IDS = {Alchemy = 171, Blacksmithing = 164, Cooking = 185, Enchanting = 333, Engineering = 202,
    ['First Aid'] = 129, Leatherworking = 165, Mining = 186, Tailoring = 197}
-- The station a profession's path crafts need (ProfessionPathFacts.Stations). Cooking needs none: a cook can light a
-- Basic Campfire anywhere.
local STATION = {Blacksmithing = 'anvil', Mining = 'forge'}
local RANK_NAME = {[150] = 'Journeyman', [225] = 'Expert', [300] = 'Artisan'}
-- Basic crafting supplies a vendor sells, and the profession whose supply vendor has them (a trade supplier sells all).
local SUPPLY = {
    [3371] = 'Alchemy', [3372] = 'Alchemy', [8925] = 'Alchemy', [18256] = 'Alchemy',
    [2320] = 'Tailoring', [2321] = 'Tailoring', [4291] = 'Tailoring', [8343] = 'Tailoring', [14341] = 'Tailoring',
    [2324] = 'Tailoring', [2604] = 'Tailoring', [2605] = 'Tailoring', [4340] = 'Tailoring', [4341] = 'Tailoring',
    [4342] = 'Tailoring', [6260] = 'Tailoring', [6261] = 'Tailoring', [10290] = 'Tailoring',
    [4289] = 'Leatherworking',
    [2880] = 'Blacksmithing', [3466] = 'Blacksmithing', [3857] = 'Blacksmithing',
    [4399] = 'Engineering', [4400] = 'Engineering', [10647] = 'Engineering', [10648] = 'Engineering',
    [4470] = 'Enchanting', [11291] = 'Enchanting', [6217] = 'Enchanting',
    [2678] = 'Cooking', [2692] = 'Cooking', [3713] = 'Cooking',
}
-- Thread and dyes are leatherworking supplies too; coal is sold to miners as well.
local ALSO = {Leatherworking = {Tailoring = true}, Mining = {Blacksmithing = true}, Engineering = {Blacksmithing = true}}
S.SUPPLY = SUPPLY
-- Other goods that food, drink and general vendors sell and recipes use (classic facts): priced as vendor buys, never
-- as auction house buys (crafting-plan 18). Refreshing Spring Water, Ice Cold Milk, Melon Juice, Sweet Nectar,
-- Moonberry Juice, Morning Glory Dew, Rhapsody Malt, Stormwind Seasoning Herbs.
S.VENDOR_GOODS = {[159] = true, [1179] = true, [1205] = true, [1708] = true, [1645] = true, [8766] = true,
    [2894] = true, [2665] = true}
-- True when a vendor sells the item: a crafting supply or one of the vendor goods.
function S.VendorSells(item) return SUPPLY[item] ~= nil or S.VENDOR_GOODS[item] == true end
-- First Aid recipes are not in RecipeSourceFacts: bandage reagents and names (classic facts, GF's own list).
local FIRST_AID = {
    [3275] = {'Linen Bandage', {[2589] = 1}}, [3276] = {'Heavy Linen Bandage', {[2589] = 2}},
    [3277] = {'Wool Bandage', {[2592] = 1}}, [3278] = {'Heavy Wool Bandage', {[2592] = 2}},
    [7928] = {'Silk Bandage', {[4306] = 1}}, [7929] = {'Heavy Silk Bandage', {[4306] = 2}},
    [7934] = {'Anti-Venom', {[1475] = 1}}, [10840] = {'Mageweave Bandage', {[4338] = 1}},
    [10841] = {'Heavy Mageweave Bandage', {[4338] = 2}}, [18629] = {'Runecloth Bandage', {[14047] = 1}},
    [18630] = {'Heavy Runecloth Bandage', {[14047] = 2}},
}
-- What the leftover reagents are called in the end text.
local KEPT_WORD = {Alchemy = 'herbs', Tailoring = 'cloth', Leatherworking = 'leather', ['First Aid'] = 'cloth'}
-- A two-job craft (upgrade, bandages, food, bags, ammo, stones, potions) wins when it costs at most this much more
-- per skill point than the cheapest (owner, 2026-12-08).
local TWO_JOB = 1.25
local MAX_CRAFTS = 1000

local function facts() return ns.ProfessionPathFacts or NONE end
local function leveling() return ns.ProfessionLevelingData or NONE end

-- ---------------------------------------------------------------- recipe facts
local recipeIndex
local function recipeFact(id)
    if not recipeIndex then
        recipeIndex = {}
        local data = ns.RecipeSourceFacts
        for _, fact in ipairs(data and data.recipes or NONE) do recipeIndex[fact[2]] = fact end
    end
    return recipeIndex[id]
end
function S.RecipeName(id, state)
    local named = state and state.recipeNames and state.recipeNames[id]
    if named then return named end
    local fact = recipeFact(id)
    if fact and type(fact[3]) == 'string' then return fact[3] end
    local aid = FIRST_AID[id]
    return aid and aid[1] or ('Recipe ' .. tostring(id))
end
local function product(id)
    local fact = recipeFact(id)
    return fact and fact[6]
end
S.Product = product
-- The recipes that make an item (crafting-plan 24: in-between pieces such as Cured Heavy Hide, bolts and bars).
local makerIndex
local function makersOf(item)
    if not makerIndex then
        makerIndex = {}
        local data = ns.RecipeSourceFacts
        for _, fact in ipairs(data and data.recipes or NONE) do
            if fact[6] then
                local list = makerIndex[fact[6]] or {}
                list[#list + 1] = fact[2]
                makerIndex[fact[6]] = list
            end
        end
    end
    return makerIndex[item] or NONE
end
-- Items in id order, so a recipe's reagents are read the same way every time.
local function sortedItems(reagents)
    local out = {}
    for item in pairs(reagents or NONE) do out[#out + 1] = item end
    table.sort(out)
    return out
end
-- Reagents {itemID = quantity}: the character's own book first, then GF's facts.
function S.Reagents(id, state)
    local own = state and state.reagents and state.reagents[id]
    if own and next(own) then return own end
    local data = ns.RecipeSourceFacts
    local list = data and data.ingredients and data.ingredients[id]
    if list and #list > 0 then
        local out = {}
        for _, entry in ipairs(list) do out[entry[1]] = (out[entry[1]] or 0) + entry[2] end
        return out
    end
    local aid = FIRST_AID[id]
    return aid and aid[2]
end
local function bands(id, state)
    local own = state and state.bands and state.bands[id]
    if own then return own end
    local p = ns.ProfessionProgression
    return p and p.Thresholds and p.Thresholds(id)
end
local function chance(id, rank, state)
    local b = bands(id, state)
    if not b then return 0, 1 end
    local p = ns.ProfessionProgression
    local c = p and p.SkillChance and p.SkillChance(b, rank)
    return c or 0, b.skillUps or 1
end
-- The path bracket for this skill: the recipes ProfessionLevelingData.Crafts lists for it (a bracket's number is where
-- it ends) and that bracket's end.
local function bracket(profession, rank)
    for _, band in ipairs(leveling().Crafts and leveling().Crafts[profession] or NONE) do
        if rank < band[1] then
            local out = {}
            for i = 2, #band do out[#out + 1] = band[i] end
            return out, band[1]
        end
    end
end
local function pathRecipes(profession)
    local out = {}
    for _, band in ipairs(leveling().Crafts and leveling().Crafts[profession] or NONE) do
        for i = 2, #band do out[band[i]] = true end
    end
    return out
end

-- ---------------------------------------------------------------- the town
-- What a trainer can teach, from the title: recipes below this skill. An Expert-titled crafter (Tarn, Karolek)
-- teaches recipes up to skill 150 only: every one of the owner's twelve trainer captures of them stops there
-- (crafting-plan 25), while Artisan-titled ones (Una, Kitta Firewind) go on to 200-225.
local function trainerCap(role)
    role = tostring(role or '')
    if role:find('^Expert ') then return 151 end
    if role:find('Artisan') or role:find('Master') or role:find('Superior') then return 300 end
    if role:find('Expert') then return 225 end
    if role:find('Journeyman') or role:find('Junior') or role:find('Apprentice') then return 150 end
    return 225
end
-- Which rank a crafter teaches, from the title (crafting-plan 25): Journeyman- and Expert-titled trainers teach up to
-- Journeyman, Artisan-titled ones (Una, Telonis) Expert, Master-titled ones (Hahrana Ironhide) Artisan. The same
-- trainers as TrainingErrands.RANK_TRAINERS. Any other title (gathering, cooking, an untitled trainer) teaches every
-- rank its recipes reach.
local function rankCap(role)
    role = tostring(role or '')
    if role:find('^Master ') then return 300 end
    if role:find('^Artisan ') then return 225 end
    if role:find('^Expert ') or role:find('^Journeyman ') then return 150 end
    return trainerCap(role)
end
local function stationsAt(name, mapID)
    for _, place in ipairs(facts().Stations or NONE) do
        if place.name == name and place.uiMapID == mapID then return place end
    end
end
local function supplyAt(name, mapID)
    local towns = ns.CraftingTownFacts and ns.CraftingTownFacts.Towns or NONE
    for _, town in ipairs(towns) do
        if town.name == name and town.uiMapID == mapID then return town.sells end
    end
    return NONE
end
-- The town the player stands in, for the session: its stations, supply vendors and profession trainers.
-- `near(site)` says whether a trainer's spot ({mapID, x, y}) is in town; a capital counts its whole map.
function S.Town(name, mapID, faction, capital, near)
    if type(name) ~= 'string' or type(mapID) ~= 'number' then return nil end
    local place = stationsAt(name, mapID) or NONE
    local town = {key = name .. ':' .. mapID, name = name, mapID = mapID, capital = capital == true, faction = faction,
        stations = {anvil = place.anvil ~= nil, forge = place.forge ~= nil, fire = place.fire ~= nil},
        vendors = {}, trainers = {}, near = near}
    for _, v in ipairs(supplyAt(name, mapID)) do
        town.vendors[#town.vendors + 1] = {npcID = v[1], name = v[2], what = v[3], mapID = mapID, x = v[4], y = v[5]}
    end
    local roster = ns.ProfessionOnboardingTrainers or NONE
    for _, profession in ipairs(CRAFTS) do
        for _, site in ipairs(roster[SKILL_IDS[profession]] or NONE) do
            local side = site.faction == nil or site.faction == 'Both' or site.faction == 'Neutral' or site.faction == faction
            local here = site.mapID == mapID and (capital or (near and near(site)))
            if side and here then
                local list = town.trainers[profession] or {}
                list[#list + 1] = {npcID = site.npcID, name = site.name, cap = trainerCap(site.role),
                    rank = rankCap(site.role), mapID = site.mapID,
                    x = site.x, y = site.y}
                town.trainers[profession] = list
            end
        end
    end
    return town
end
-- The trainer here whose recipes reach `cap` (`what` = 'cap'), or who teaches the rank `cap` (`what` = 'rank'); of
-- several, the one who reaches least past it.
local function trainerFor(town, profession, cap, what)
    what = what or 'cap'
    local best
    for _, t in ipairs(town.trainers[profession] or NONE) do
        if t[what] >= cap and (not best or t[what] < best[what]) then best = t end
    end
    return best
end
local function supplierFor(town, profession, item)
    local kind = SUPPLY[item]
    if not kind then return nil end
    local also = ALSO[profession] or NONE
    for _, v in ipairs(town.vendors) do
        if v.what == kind or v.what == profession and (kind == profession or also[kind]) then return v end
    end
    for _, v in ipairs(town.vendors) do if v.what == 'trade' then return v end end
end
-- A vendor of a path recipe in this town (ProfessionPathFacts vendors, placed by RecipeSourceFacts).
local function recipeVendorHere(town, teach)
    local placed = ns.RecipeSourceFacts and ns.RecipeSourceFacts.entities and ns.RecipeSourceFacts.entities.Vendor or NONE
    for _, npc in ipairs(teach.vendors or NONE) do
        local v = placed[npc]
        local spot = v and {mapID = v[3], x = v[4], y = v[5]}
        if v and v[3] == town.mapID and (not v[6] or v[6] == 'Neutral' or v[6] == town.faction)
            and (town.capital or town.near and town.near(spot)) then
            return {npcID = npc, name = v[1], mapID = v[3], x = v[4], y = v[5]}
        end
    end
end

-- ---------------------------------------------------------------- one profession's session
local function rankGates()
    return ns.PlanData and ns.PlanData.rankGates or NONE
end
local function nextGate(cap)
    for _, g in ipairs(rankGates()) do
        if g.cap > cap then return g end
    end
end
-- A rank only a book or a quest unlocks (ProfessionLevelingData.Training): never trained inline.
local function special(profession, cap)
    local t = leveling().Training and leveling().Training[profession]
    local s = t and t[cap]
    return s and (s.itemID or s.questID) and s
end
local function teachOf(id) return facts().Teach and facts().Teach[id] end
local function known(state, id)
    local k = state.known
    if type(k) == 'function' then return k(id) == true end
    return type(k) == 'table' and k[id] == true
end

local function planProfession(state, town, profession)
    local skill = state.skills and state.skills[profession]
    if not (skill and type(skill.rank) == 'number' and skill.rank > 0 and type(skill.cap) == 'number') then return nil end
    local need = STATION[profession]
    if need and not town.stations[need] then return nil end
    -- The bags, read on demand (the state's inventory may itself read the game lazily).
    local stock = setmetatable({}, {__index = function(t, id)
        local n = state.inventory and state.inventory[id] or 0
        rawset(t, id, n)
        return n
    end})
    local rank, cap, level = skill.rank, skill.cap, state.level or 1
    local learned, trainedRanks = {}, {}
    local events, steps, buys, recipeBuys = {}, {}, {}, {}
    local current, crafts, sure = nil, 0, true
    local reason
    local function usable(id, r)
        local t = teachOf(id)
        if learned[id] or known(state, id) then return 'known' end
        if not t then return nil end
        if t[2] == 'default' then return 'known' end
        if t[2] == 'trainer' and (t[3] or 1) <= r then
            local trainer = trainerFor(town, profession, (t[3] or 1) + 1)
            if trainer then return 'train', trainer end
        elseif t[2] == 'vendor' then
            local vendor = recipeVendorHere(town, t)
            if vendor then return 'buy', vendor end
        end
    end
    -- In-between pieces (crafting-plan 24, owner chose A): a reagent no vendor here sells that the character can make
    -- here from the bags, even when that craft gives no skill-up. The maker is known, or its own profession's
    -- trainer here teaches it, and its station is in town. Returns the recipe, how ('known' or 'train') and the trainer.
    -- Each craft is taken to make one piece.
    local function maker(item, r)
        for _, m in ipairs(makersOf(item)) do
            local makerProfession = S.ProfessionOf(m, state)
            local station = STATION[makerProfession]
            if not station or town.stations[station] then
                if learned[m] or known(state, m) then return m, 'known' end
                if makerProfession == profession then
                    local how, who = usable(m, r)
                    if how == 'train' then return m, how, who end
                end
            end
        end
    end
    local function vendorHere(item) return supplierFor(town, profession, item) ~= nil end
    -- What one craft of the recipe takes from the bags, in-between pieces made from their raw materials first:
    -- {item = count}, or nil when the bags can't cover it. Raw materials two reagents share are counted once.
    local function oneCraft(id, r)
        local reagents = S.Reagents(id, state)
        if not reagents or not next(reagents) then return nil end
        local need = {}
        for item, qty in pairs(reagents) do
            if not vendorHere(item) then need[item] = (need[item] or 0) + qty end
        end
        local made, raws = {}, {}
        for item, qty in pairs(need) do
            local short = qty - (stock[item] or 0)
            if short > 0 then
                local m = maker(item, r)
                if not m then return nil end
                made[item] = short
                for raw, rawQty in pairs(S.Reagents(m, state) or NONE) do
                    if not vendorHere(raw) then raws[raw] = (raws[raw] or 0) + rawQty * short end
                end
            end
        end
        for raw, n in pairs(raws) do need[raw] = (need[raw] or 0) + n end
        for item, n in pairs(need) do
            if not made[item] and (stock[item] or 0) < n then return nil end
        end
        return need
    end
    -- How many of this recipe the bags (and vendors here, and in-between pieces made here) allow: for the chooser's
    -- tie-break only (oneCraft decides whether a craft fits).
    local function craftable(id, r)
        if not oneCraft(id, r) then return 0 end
        local reagents = S.Reagents(id, state)
        local n = math.huge
        for item, qty in pairs(reagents) do
            if not vendorHere(item) then n = min(n, floor((stock[item] or 0) / qty)) end
        end
        return max(1, n == math.huge and 1 or n)
    end
    -- Take reagents from the bags; what's short is bought (vendor reagents) or made (in-between pieces) first.
    -- `orMake` is false for an in-between piece's own raw materials: pieces are made one step deep.
    local prep, prepOrder = {}, {}
    local function take(item, qty, r, orMake)
        local have = stock[item] or 0
        if have >= qty then stock[item] = have - qty; return end
        stock[item] = 0
        local short = qty - have
        local recipe, how, trainer = nil, nil, nil
        if orMake and not vendorHere(item) then recipe, how, trainer = maker(item, r) end
        if not recipe then buys[item] = (buys[item] or 0) + short; return end
        if how == 'train' then
            events[#events + 1] = {kind = 'recipe', id = recipe, at = r, trainer = trainer}
            learned[recipe] = true
        end
        local raws = S.Reagents(recipe, state)
        for _, raw in ipairs(sortedItems(raws)) do take(raw, raws[raw] * short, r, false) end
        if not prep[recipe] then prep[recipe] = 0; prepOrder[#prepOrder + 1] = recipe end
        prep[recipe] = prep[recipe] + short
        if S.ProfessionOf(recipe, state) == profession then
            local c, ups = chance(recipe, r, state)
            if c > 0 and c < 1 then sure = false end
            rank = min(cap, rank + short * c * ups)
        end
    end
    local function costPerPoint(id, c, ups)
        local cost = 0
        -- A reagent without a known price counts as 1 copper, so fewer reagents per point still wins.
        for item, qty in pairs(S.Reagents(id, state) or NONE) do cost = cost + (state.prices and state.prices[item] or 1) * qty end
        return cost / (c * ups)
    end
    local function choose(r)
        local list = bracket(profession, r)
        if not list then return nil end
        local best, cheapest = {}, nil
        for order, id in ipairs(list) do
            local how, who = usable(id, r)
            local c, ups = chance(id, r, state)
            if how and c > 0 and oneCraft(id, r) then
                local entry = {id = id, how = how, who = who, chance = c, ups = ups, order = order, left = craftable(id, r),
                    cost = costPerPoint(id, c, ups),
                    twoJob = state.twoJob and state.twoJob[id] or state.upgrades and state.upgrades[id] or false}
                best[#best + 1] = entry
                if not cheapest or entry.cost < cheapest then cheapest = entry.cost end
            end
        end
        if #best == 0 then return nil end
        table.sort(best, function(a, b)
            local aj = a.twoJob and a.cost <= cheapest * TWO_JOB + 1e-9
            local bj = b.twoJob and b.cost <= cheapest * TWO_JOB + 1e-9
            if aj ~= bj then return aj end
            if a.cost ~= b.cost then return a.cost < b.cost end
            -- Even costs: the recipe the bags allow most of, so the reagents last longest.
            if a.left ~= b.left then return a.left > b.left end
            return a.order < b.order
        end)
        return best[1]
    end
    -- The piece that stops the path at this skill (crafting-plan 24): a recipe whose main material the bags hold
    -- (enough for one craft, and more of it per craft than what's lacking) with one in-between piece lacking that
    -- nothing here can make from the bags. Returns the piece, the recipe, the piece's maker and its raw material.
    local function missingPiece(r)
        for _, id in ipairs(bracket(profession, r) or NONE) do
            if usable(id, r) and chance(id, r, state) > 0 then
                local reagents = S.Reagents(id, state) or NONE
                local held, lacking = 0, {}
                for _, item in ipairs(sortedItems(reagents)) do
                    if not vendorHere(item) then
                        if (stock[item] or 0) >= reagents[item] then held = held + reagents[item]
                        else lacking[#lacking + 1] = item end
                    end
                end
                local item = lacking[1]
                local m = item and makersOf(item)[1]
                if #lacking == 1 and m and held > reagents[item] then
                    local raw
                    for _, rawItem in ipairs(sortedItems(S.Reagents(m, state))) do
                        if not vendorHere(rawItem) then raw = rawItem; break end
                    end
                    return {item = item, recipe = id, maker = m, raw = raw}
                end
            end
        end
    end
    while crafts < MAX_CRAFTS do
        local whole = floor(rank)
        -- A rank the trainer here teaches, once the skill and level allow it.
        local gate = nextGate(cap)
        if gate and not trainedRanks[gate.cap] and whole >= gate.skill and level >= gate.level
            and not special(profession, cap) then
            local trainer = trainerFor(town, profession, gate.cap, 'rank')
            if trainer then
                trainedRanks[gate.cap] = true
                events[#events + 1] = {kind = 'rank', rank = gate.cap, at = whole, trainer = trainer}
                cap = gate.cap
            end
        end
        if whole >= cap then
            gate = nextGate(cap)
            if not gate then reason = {kind = 'max', at = cap}
            elseif special(profession, cap) then reason = {kind = 'special', at = cap, title = special(profession, cap).title}
            elseif level < gate.level then reason = {kind = 'level', at = cap, level = gate.level}
            else reason = {kind = 'trainer', at = cap, rank = gate.cap} end
            break
        end
        do
            current = choose(whole)
            if not current then
                local live = false
                for _, id in ipairs(bracket(profession, whole) or NONE) do
                    if usable(id, whole) and chance(id, whole, state) > 0 then live = true end
                end
                reason = {kind = live and 'reagents' or 'gray', at = whole}
                break
            end
            if current.how == 'train' then
                events[#events + 1] = {kind = 'recipe', id = current.id, at = whole, trainer = current.who}
                learned[current.id] = true
            elseif current.how == 'buy' then
                recipeBuys[#recipeBuys + 1] = {id = current.id, vendor = current.who}
                learned[current.id] = true
            end
            current.how = 'known'
        end
        local c, ups = chance(current.id, whole, state)
        if c < 1 then sure = false end
        local reagents = S.Reagents(current.id, state)
        for _, item in ipairs(sortedItems(reagents)) do take(item, reagents[item], whole, true) end
        local last = steps[#steps]
        if last and last.id == current.id then last.count = last.count + 1
        else steps[#steps + 1] = {id = current.id, count = 1, from = whole} end
        crafts = crafts + 1
        rank = min(cap, rank + c * ups)
    end
    if crafts == 0 then
        -- Nothing to craft, but the bags hold some of a path recipe's reagents: one line naming the piece that's
        -- missing (crafting-plan 24), never an empty list. Empty bags show nothing.
        local missing = reason and reason.kind == 'reagents' and missingPiece(floor(rank))
        if not missing then return nil end
        return {profession = profession, town = town.key, from = skill.rank, to = skill.rank, sure = true, steps = {},
            events = {}, buys = {}, recipeBuys = {}, reason = reason, kept = 0, missing = missing}
    end
    -- Upgrades the character can craft join the session (marked), when not already on it.
    local upgradeSteps = {}
    for id in pairs(state.upgrades or NONE) do
        local t = teachOf(id)
        if (not t or t[1] == profession) and S.ProfessionOf(id, state) == profession and oneCraft(id, floor(rank))
            and (known(state, id) or learned[id]) then
            local on = false
            for _, st in ipairs(steps) do if st.id == id then on = true end end
            if not on then
                local reagents = S.Reagents(id, state)
                for _, item in ipairs(sortedItems(reagents)) do take(item, reagents[item], floor(rank), true) end
                upgradeSteps[#upgradeSteps + 1] = {id = id, count = 1, upgrade = true}
            end
        end
    end
    table.sort(upgradeSteps, function(a, b) return a.id < b.id end)
    for _, st in ipairs(upgradeSteps) do steps[#steps + 1] = st end
    -- In-between pieces come first: they're made before the crafts that use them.
    if #prepOrder > 0 then
        local all = {}
        for _, m in ipairs(prepOrder) do all[#all + 1] = {id = m, count = prep[m], prep = true} end
        for _, st in ipairs(steps) do all[#all + 1] = st end
        steps = all
    end
    for _, st in ipairs(steps) do
        if state.upgrades and state.upgrades[st.id] then st.upgrade = true end
    end
    -- Reagents the path still uses, left over: kept for later.
    local uses = {}
    for id in pairs(pathRecipes(profession)) do
        for item in pairs(S.Reagents(id, state) or NONE) do if not SUPPLY[item] then uses[item] = true end end
    end
    local kept = 0
    for item in pairs(uses) do kept = kept + (stock[item] or 0) end
    local vendorBuys = {}
    for item, n in pairs(buys) do
        vendorBuys[#vendorBuys + 1] = {item = item, count = n, vendor = supplierFor(town, profession, item)}
    end
    table.sort(vendorBuys, function(a, b) return a.item < b.item end)
    return {profession = profession, town = town.key, from = skill.rank, to = floor(rank + 1e-6), sure = sure,
        steps = steps, events = events, buys = vendorBuys, recipeBuys = recipeBuys, reason = reason, kept = kept}
end
function S.ProfessionOf(id, state)
    local own = state and state.recipeProfessions and state.recipeProfessions[id]
    if own then return own end
    local t = teachOf(id)
    if t then return t[1] end
    local fact = recipeFact(id)
    local data = ns.RecipeSourceFacts
    return fact and data and data.professions and data.professions[fact[1]]
end

-- Every profession's session at this town, by profession name. state: level, skills {[profession] = {rank, cap}},
-- known (set or function of spellID), inventory, prices, twoJob/upgrades (sets of spellID), reagents/recipeNames
-- (from the character's own book).
function S.Plan(state, town)
    local out = {}
    if type(state) ~= 'table' or type(town) ~= 'table' then return out end
    for _, profession in ipairs(CRAFTS) do
        local session = planProfession(state, town, profession)
        if session then out[#out + 1] = session end
    end
    return out
end

-- ---------------------------------------------------------------- progress
-- The session as first offered in this town stays the yardstick while the player crafts: each recipe's count is
-- done/total against it. A fresh plan with more crafts than are left (new reagents) starts the count again.
-- Returns the view to show and the yardstick to keep: {town, from, totals = {{id, total, upgrade}, ...}}.
function S.Merge(frozen, fresh)
    if not fresh then return nil, nil end
    local remaining = {}
    for _, st in ipairs(fresh.steps) do remaining[st.id] = (remaining[st.id] or 0) + st.count end
    if frozen and frozen.town == fresh.town then
        -- More left than the total (new reagents, or the plan shifted): the total grows, the start stays.
        for _, t in ipairs(frozen.totals) do t.total = max(t.total, remaining[t.id] or 0) end
    else frozen = nil end
    if not frozen then
        frozen = {town = fresh.town, from = fresh.from, totals = {}}
    end
    local seen = {}
    for _, t in ipairs(frozen.totals) do seen[t.id] = true end
    for _, st in ipairs(fresh.steps) do
        if not seen[st.id] then
            seen[st.id] = true
            frozen.totals[#frozen.totals + 1] = {id = st.id, total = remaining[st.id], upgrade = st.upgrade}
        end
    end
    local view = {}
    for k, v in pairs(fresh) do view[k] = v end
    view.now, view.from, view.counts = fresh.from, frozen.from, {}
    for i, t in ipairs(frozen.totals) do
        view.counts[i] = {id = t.id, done = t.total - (remaining[t.id] or 0), total = t.total, upgrade = t.upgrade}
    end
    return view, frozen
end

-- ---------------------------------------------------------------- rows
local UNCOUNTED = {Thread = true, Flux = true, Salt = true, Coal = true, Wood = true, Bleach = true, Spices = true,
    Water = true, Milk = true, Flour = true, Ink = true, Parchment = true}
local function plural(name, n)
    if n == 1 then return name end
    local last = name:match('(%a+)$') or ''
    if UNCOUNTED[last] or name:sub(-1) == 's' then return name end
    return name .. 's'
end
local function endText(session)
    local r, kept = session.reason or NONE, session.kept or 0
    local word = KEPT_WORD[session.profession] or 'reagents'
    local tail = kept > 0 and format(' \194\183 %d %s kept for later', kept, word) or ''
    if r.kind == 'level' then return format('Stops at %d: capped until level %d', r.at, r.level) .. tail end
    if r.kind == 'trainer' then
        return format('Stops at %d: train %s %s at a trainer', r.at, RANK_NAME[r.rank] or 'the next rank', session.profession) .. tail
    end
    if r.kind == 'special' then return format('Stops at %d: %s unlocks the next rank', r.at, tostring(r.title)) .. tail end
    if r.kind == 'max' then return format('Ends at %d', r.at) end
    if r.kind == 'gray' then return 'Nothing in your bags gives a skill-up from here' .. tail end
    return format('Ends when the %s run out', word)
end
S.EndText = endText
local ID = 'gf-craft:'
-- The session's rows, in order: vendor reagents and recipes to buy, training due now, the session, later training.
-- `view` is S.Merge's view (counts); `name(itemID)` names reagents.
function S.Rows(view, name, state)
    if not view then return {} end
    local p = view.profession
    local rows = {}
    local function row(kind, title, detail, extra)
        local r = {id = ID .. kind .. ':' .. p .. (extra and extra.key and ':' .. extra.key or ''), kind = 'profession',
            integratedProfession = true, hubErrand = true, craftSession = kind, category = 'Crafting', craftReady = true,
            profession = p, townKey = view.town, title = title, detail = detail, body = detail}
        for k, v in pairs(extra or NONE) do if k ~= 'key' then r[k] = v end end
        rows[#rows + 1] = r
        return r
    end
    local function label(id) return name and name(id) or ('Item ' .. id) end
    local missing = view.missing
    if missing then
        local MANY = 2 -- any count above one: the plural
        local how = missing.raw and format('make it from %s: gather or buy them', plural(label(missing.raw), MANY))
            or 'gather or buy it'
        local piece = label(missing.item)
        -- The Professions section reads the piece's name from needName (crafting-plan 24).
        row('missing', format('%s: needs %s', p, piece),
            format('For %s \194\183 %s', S.RecipeName(missing.recipe, state), how),
            {itemID = missing.item, needName = piece,
                recipe = {name = S.RecipeName(missing.recipe, state), spellID = missing.recipe}})
    end
    for _, b in ipairs(view.buys) do
        local who = b.vendor and b.vendor.name or 'a trade supplier'
        row('buy', format('Buy %d %s', b.count, plural(label(b.item), b.count)), who .. ' \194\183 for the whole session',
            {key = b.item, itemID = b.item, destination = b.vendor and {mapID = b.vendor.mapID, x = b.vendor.x, y = b.vendor.y, name = b.vendor.name}})
    end
    for _, b in ipairs(view.recipeBuys) do
        local v = b.vendor
        row('recipe', 'Buy ' .. S.RecipeName(b.id, state), v.name, {key = b.id, kind = 'recipe',
            destination = {mapID = v.mapID, x = v.x, y = v.y, name = v.name}})
    end
    local function train(e)
        local title = e.kind == 'rank' and format('Train %s %s', RANK_NAME[e.rank] or 'the next rank', p)
            or 'Train ' .. S.RecipeName(e.id, state)
        local when = e.at <= (view.now or view.from) and 'now' or format('at %s %d', p, e.at)
        row('train', title, e.trainer.name .. ' \194\183 ' .. when, {key = e.kind == 'rank' and 'rank' .. e.rank or e.id,
            destination = {mapID = e.trainer.mapID, x = e.trainer.x, y = e.trainer.y, name = e.trainer.name}})
    end
    for _, e in ipairs(view.events) do if e.at <= (view.now or view.from) then train(e) end end
    local parts, first = {}, nil
    for _, c in ipairs(view.counts) do
        if c.done < c.total then
            first = first or c
            parts[#parts + 1] = format('%s %d/%d%s', S.RecipeName(c.id, state), c.done, c.total, c.upgrade and ' (upgrade)' or '')
        end
    end
    if first then
        local title = format('Crafting session \194\183 %s %d to %s%d', p, view.from, view.sure and '' or 'about ', view.to)
        local detail = concat(parts, ', then ') .. '\n' .. endText(view)
        -- The Professions section (ticket 12) reads where the session ends and why from these.
        row('session', title, detail, {recipe = {name = S.RecipeName(first.id, state), spellID = first.id},
            itemID = product(first.id), sessionTo = view.to, sessionSure = view.sure, sessionReason = view.reason,
            sessionKept = view.kept})
    end
    for _, e in ipairs(view.events) do if e.at > (view.now or view.from) then train(e) end end
    return rows
end

-- ---------------------------------------------------------------- the step list
-- Where the session's rows go: after the steps the ring put at this Hub (hubPlaced(row)), before the first other quest
-- step; off a ring, before the first quest step. Every other row keeps its place and order.
function S.Insert(rows, add, hubPlaced)
    if not add or #add == 0 then return rows end
    local at = #rows + 1
    for i, row in ipairs(rows) do
        if row.quest and not (hubPlaced and hubPlaced(row)) then at = i; break end
    end
    local out = {}
    for i = 1, at - 1 do out[#out + 1] = rows[i] end
    for _, row in ipairs(add) do out[#out + 1] = row end
    for i = at, #rows do out[#out + 1] = rows[i] end
    return out
end
-- A skipped session stays skipped in that town and is offered again at the next Hub or city.
-- skips[profession] = the town key it was skipped in; returns whether it is skipped here (and forgets old skips).
function S.Skipped(skips, profession, townKey)
    local at = skips and skips[profession]
    if not at then return false end
    if at == townKey then return true end
    skips[profession] = nil
    return false
end
