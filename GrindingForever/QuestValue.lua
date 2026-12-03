-- Quest value: what a quest is worth to this character right now.
-- Owner decisions: gear beats XP; then big XP, profession gains and gold.
-- Reward lists come from QuestRewardData.lua (open, credited sources). Item names, levels,
-- slots and stats are read live from the game client, so nothing here guesses item stats.
-- GF's step order gets a bounded bonus for valuable quests (never above urgent steps),
-- and the step shows why. "/gfp value" lists what GF values most right now.
local _, ns = ...
local E = ns.Forever
local V = {}
ns.QuestValue = V
if not E then return end
local call, public = E.Call, E.Public

local function num(v) if public(v) and type(v) == 'number' then return v end end
local function str(v) if public(v) and type(v) == 'string' and v ~= '' then return v end end

-- Approximate leveling weights per role. Stamina and Armor count because survivability
-- and less downtime are why gear matters while leveling.
local WEIGHTS = {
    agility = {AGI = 1.0, STR = 0.5, STA = 0.6, AP = 0.45, RAP = 0.35, CRIT = 0.8, HIT = 0.8, ARMOR = 0.02, INT = 0.05, SPI = 0.1, DPS = 2.5},
    strength = {STR = 1.0, AGI = 0.6, STA = 0.7, AP = 0.45, CRIT = 0.8, HIT = 0.8, ARMOR = 0.03, DEF = 0.3, DPS = 2.5},
    feral = {STR = 1.0, AGI = 0.9, STA = 0.7, AP = 0.5, CRIT = 0.8, HIT = 0.8, ARMOR = 0.03, DPS = 0},
    caster = {INT = 0.8, SPI = 0.4, STA = 0.5, SP = 1.0, SPELLCRIT = 0.7, SPELLHIT = 0.8, MP5 = 0.8, ARMOR = 0.005, DPS = 0},
    healer = {INT = 0.9, SPI = 0.7, STA = 0.4, SP = 0.9, HEAL = 0.9, MP5 = 1.0, ARMOR = 0.005, DPS = 0},
}
V.WEIGHTS = WEIGHTS
local STAT_KEYS = {
    ITEM_MOD_AGILITY_SHORT = 'AGI', ITEM_MOD_STRENGTH_SHORT = 'STR', ITEM_MOD_STAMINA_SHORT = 'STA',
    ITEM_MOD_INTELLECT_SHORT = 'INT', ITEM_MOD_SPIRIT_SHORT = 'SPI', ITEM_MOD_ATTACK_POWER_SHORT = 'AP',
    ITEM_MOD_RANGED_ATTACK_POWER_SHORT = 'RAP', ITEM_MOD_CRIT_RATING_SHORT = 'CRIT', ITEM_MOD_HIT_RATING_SHORT = 'HIT',
    ITEM_MOD_CRIT_SPELL_RATING_SHORT = 'SPELLCRIT', ITEM_MOD_HIT_SPELL_RATING_SHORT = 'SPELLHIT',
    ITEM_MOD_SPELL_POWER_SHORT = 'SP', ITEM_MOD_SPELL_DAMAGE_DONE_SHORT = 'SP', ITEM_MOD_SPELL_HEALING_DONE_SHORT = 'HEAL',
    ITEM_MOD_MANA_REGENERATION_SHORT = 'MP5', ITEM_MOD_DEFENSE_SKILL_RATING_SHORT = 'DEF',
    ITEM_MOD_ARMOR_SHORT = 'ARMOR', RESISTANCE0_NAME = 'ARMOR', ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 'DPS',
}
-- Talent tree order per class -> role.
local ROLES = {
    WARRIOR = {'strength', 'strength', 'strength'}, PALADIN = {'healer', 'strength', 'strength'},
    HUNTER = {'agility', 'agility', 'agility'}, ROGUE = {'agility', 'agility', 'agility'},
    PRIEST = {'healer', 'healer', 'caster'}, SHAMAN = {'caster', 'agility', 'healer'},
    MAGE = {'caster', 'caster', 'caster'}, WARLOCK = {'caster', 'caster', 'caster'},
    DRUID = {'caster', 'feral', 'healer'},
}
local DEFAULT_ROLE = {WARRIOR = 'strength', PALADIN = 'strength', HUNTER = 'agility', ROGUE = 'agility',
    PRIEST = 'healer', SHAMAN = 'agility', MAGE = 'caster', WARLOCK = 'caster', DRUID = 'caster'}
-- Talent tree names -> role (names are steadier than tab positions across client builds).
local TREE_ROLES = {
    ['Feral Combat'] = 'feral', Feral = 'feral', Balance = 'caster', Restoration = 'healer', Elemental = 'caster', Enhancement = 'agility',
    Holy = 'healer', Discipline = 'healer', Shadow = 'caster', Protection = 'strength', Retribution = 'strength',
    Arms = 'strength', Fury = 'strength', ['Beast Mastery'] = 'agility', Marksmanship = 'agility', Survival = 'agility',
    Assassination = 'agility', Combat = 'agility', Subtlety = 'agility', Arcane = 'caster', Fire = 'caster',
    Frost = 'caster', Affliction = 'caster', Demonology = 'caster', Destruction = 'caster',
}
local RESTORATION = {DRUID = 'healer', SHAMAN = 'healer'}
-- Armor subclass -> level the class can wear it (nil = never). Subclass 0 (rings, necks, trinkets) is open to all.
local ARMOR = {
    WARRIOR = {[1] = 0, [2] = 0, [3] = 0, [4] = 40, [6] = 0}, PALADIN = {[1] = 0, [2] = 0, [3] = 0, [4] = 40, [6] = 0, [7] = 0},
    HUNTER = {[1] = 0, [2] = 0, [3] = 40}, ROGUE = {[1] = 0, [2] = 0}, PRIEST = {[1] = 0},
    SHAMAN = {[1] = 0, [2] = 0, [3] = 40, [6] = 0, [9] = 0}, MAGE = {[1] = 0}, WARLOCK = {[1] = 0},
    DRUID = {[1] = 0, [2] = 0, [8] = 0},
}
local function set(list) local out = {} for _, v in ipairs(list) do out[v] = true end return out end
local WEAPONS = {
    WARRIOR = set({0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 13, 15, 16, 18}), PALADIN = set({0, 1, 4, 5, 6, 7, 8}),
    HUNTER = set({0, 1, 2, 3, 6, 7, 8, 10, 13, 15, 16, 18}), ROGUE = set({2, 3, 4, 7, 13, 15, 16, 18}),
    PRIEST = set({4, 10, 15, 19}), SHAMAN = set({0, 1, 4, 5, 10, 13, 15}), MAGE = set({7, 10, 15, 19}),
    WARLOCK = set({7, 10, 15, 19}), DRUID = set({4, 5, 6, 10, 13, 15}),
}
-- Race and class pairs that cannot use a weapon type on Forever (Wowhead Forever weapon trainer guide, 2026-11-19):
-- Skyborne druids no daggers or one-handed maces; Human and Skyborne hunters no bows, guns, daggers or one-handed
-- axes; Skyborne warriors only bows, crossbows, guns, fist weapons, polearms and staves.
local NO_WEAPONS = {
    DRUID = {Skyborne = set({15, 4})},
    HUNTER = {Human = set({2, 3, 15, 0}), Skyborne = set({2, 3, 15, 0})},
    WARRIOR = {Skyborne = set({16, 15, 0, 4, 7, 1, 5, 8})},
}
V.Weapons, V.NoWeapons = WEAPONS, NO_WEAPONS
local SLOTS = {
    INVTYPE_HEAD = {1}, INVTYPE_NECK = {2}, INVTYPE_SHOULDER = {3}, INVTYPE_CHEST = {5}, INVTYPE_ROBE = {5},
    INVTYPE_WAIST = {6}, INVTYPE_LEGS = {7}, INVTYPE_FEET = {8}, INVTYPE_WRIST = {9}, INVTYPE_HAND = {10},
    INVTYPE_FINGER = {11, 12}, INVTYPE_TRINKET = {13, 14}, INVTYPE_CLOAK = {15}, INVTYPE_WEAPON = {16},
    INVTYPE_2HWEAPON = {16}, INVTYPE_WEAPONMAINHAND = {16}, INVTYPE_WEAPONOFFHAND = {17}, INVTYPE_SHIELD = {17},
    INVTYPE_HOLDABLE = {17}, INVTYPE_RANGED = {18}, INVTYPE_RANGEDRIGHT = {18}, INVTYPE_THROWN = {18}, INVTYPE_RELIC = {18},
}
local SLOT_NAMES = {[1] = 'head', [2] = 'neck', [3] = 'shoulders', [5] = 'chest', [6] = 'waist', [7] = 'legs', [8] = 'feet',
    [9] = 'wrists', [10] = 'hands', [11] = 'finger', [12] = 'finger', [13] = 'trinket', [14] = 'trinket', [15] = 'back',
    [16] = 'main hand', [17] = 'off hand', [18] = 'ranged slot'}
local RECIPE_PROFESSIONS = {[1] = 'Leatherworking', [2] = 'Tailoring', [3] = 'Engineering', [4] = 'Blacksmithing',
    [5] = 'Cooking', [6] = 'Alchemy', [7] = 'First Aid', [8] = 'Enchanting', [9] = 'Fishing'}

local cache, slotCache, pending, requested = {}, {}, {}, {}
local revision, roleCache = 0, nil
-- Item details are asked of the game in small batches (other addons react to every item that arrives).
local REQUESTS_PER_SECOND = 10
local budget = {second = -1, used = 0}
local function mayRequest()
    local now = num(call(GetTime))
    if not now then return true end
    local second = math.floor(now)
    if second ~= budget.second then budget.second, budget.used = second, 0 end
    if budget.used >= REQUESTS_PER_SECOND then return false end
    budget.used = budget.used + 1
    return true
end
local function dirty()
    if ns.ProfessionGuide then ns.ProfessionGuide.dirty = true end
end
local function reset(full)
    cache, slotCache = {}, {}
    if full then roleCache = nil end
    revision = revision + 1
end
V.Reset = reset

local function rewardData(quest)
    local data = ns.QuestRewardData
    return data and data.quests and data.quests[quest]
end
local function questFacts(quest)
    local data = ns.ForeverQuestData
    return data and data.quests and data.quests[quest]
end

-- XP at the character's level (turn-in XP drops once the character is 6+ levels above the quest).
function V.XPAt(xp, questLevel, level)
    if type(xp) ~= 'number' or xp <= 0 then return 0 end
    local diff = (level or 0) - (questLevel or level or 0)
    local factor = diff <= 5 and 1 or diff == 6 and 0.8 or diff == 7 and 0.6 or diff == 8 and 0.4 or diff == 9 and 0.2 or 0.1
    return math.floor(xp * factor)
end

function V.Money(copper)
    copper = math.floor(copper or 0)
    local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    local parts = {}
    if g > 0 then parts[#parts + 1] = g .. 'g' end
    if s > 0 then parts[#parts + 1] = s .. 's' end
    if c > 0 or #parts == 0 then parts[#parts + 1] = c .. 'c' end
    return table.concat(parts, ' ')
end

local function itemInfo(id)
    local name, link, quality, ilvl, reqLevel, _, _, _, equipLoc, _, sellPrice, classID, subclassID =
        call(C_Item and C_Item.GetItemInfo or GetItemInfo, id)
    if not str(name) then
        pending[id] = true
        if not requested[id] and mayRequest() then
            requested[id] = true
            local request = C_Item and C_Item.RequestLoadItemDataByID
            if request then call(request, id) end
        end
        return nil
    end
    return {id = id, name = name, link = str(link) or ('item:' .. id), quality = num(quality), level = num(ilvl),
        req = num(reqLevel) or 0, loc = str(equipLoc), sell = num(sellPrice) or 0, class = num(classID), sub = num(subclassID)}
end
V.ItemInfo = itemInfo

local function statScore(link, weights)
    local get = (C_Item and C_Item.GetItemStats) or GetItemStats
    local stats = link and call(get, link)
    if type(stats) ~= 'table' then return nil end
    local total = 0
    for key, value in pairs(stats) do
        local stat = STAT_KEYS[key]
        local weight = stat and weights[stat]
        if weight and type(value) == 'number' then total = total + weight * value end
    end
    return total
end
V.StatScore = statScore

-- Points spent in one talent tree, and the tree's name. Client builds differ in where
-- GetTalentTabInfo puts "points spent" and whether the talent group is passed, so try the
-- known shapes, then fall back to adding up talent ranks.
local function treePoints(tab, group)
    local points, name = 0, nil
    for _, args in ipairs({{tab}, {tab, false, false, group}}) do
        local a, b, c, d, e, f, g = call(GetTalentTabInfo, unpack(args))
        name = name or (str(a) and TREE_ROLES[a] and a) or (str(b) and TREE_ROLES[b] and b) or str(a)
        local values = {c, e, f, d, g}
        for i = 1, 5 do
            local n = num(values[i])
            if n and n >= 1 and n <= 61 and n % 1 == 0 then points = math.max(points, n); break end
        end
        if points > 0 then break end
    end
    if points == 0 then
        for _, args in ipairs({{}, {false, false, group}}) do
            local count = num(call(GetNumTalents, tab, unpack(args))) or num(call(GetNumTalents, tab)) or 0
            local total = 0
            for i = 1, count do
                local _, _, _, _, rank = call(GetTalentInfo, tab, i, unpack(args))
                total = total + (num(rank) or 0)
            end
            if total > 0 then points = total; break end
        end
    end
    return points, name
end

-- WoW: Forever keeps the class's three classic talent trees as groups inside one modern trait
-- tree (the reading Forever Essentials and Forever Dungeon Journal also use). Returns the trees
-- in order as {name, spent}, or nil when the client has no such tree.
local function traitTrees()
    local T, CT = C_Traits, C_ClassTalents
    if type(T) ~= 'table' or type(CT) ~= 'table' then return nil end
    local configID = num(call(CT.GetActiveConfigID))
    local S = C_SpecializationInfo
    if not configID and type(S) == 'table' then
        local specGroup = num(call(S.GetActiveSpecGroup))
        configID = specGroup and num(call(S.GetCombatConfigIDForSpecGroup, specGroup))
    end
    if not configID then return nil end
    local config = call(T.GetConfigInfo, configID)
    local treeID = type(config) == 'table' and type(config.treeIDs) == 'table' and num(config.treeIDs[1])
    if not treeID then return nil end
    local displays = call(T.GetGroupDisplayInfoByTreeID, treeID)
    if type(displays) ~= 'table' then return nil end
    local trees, byID, ids = {}, {}, {}
    for _, d in ipairs(displays) do
        if type(d) == 'table' and num(d.groupID) then
            trees[#trees + 1] = {id = d.groupID, order = num(d.orderIndex) or #trees, name = str(d.displayName), spent = 0}
        end
    end
    if #trees == 0 then return nil end
    table.sort(trees, function(a, b) return a.order < b.order end)
    for i, t in ipairs(trees) do ids[i] = t.id; byID[t.id] = t end
    local total = 0
    local currency = call(T.GetGroupCurrencyInfo, configID, ids)
    if type(currency) == 'table' then
        for _, c in ipairs(currency) do
            local t = type(c) == 'table' and byID[c.traitNodeGroupID]
            local info = t and type(c.currencyInfos) == 'table' and c.currencyInfos[1]
            local spent = type(info) == 'table' and num(info.spent)
            if spent and spent > 0 then t.spent = spent; total = total + spent end
        end
    end
    if total == 0 then -- no currency figures: add up the ranks bought in each tree's talents
        local nodes = call(T.GetTreeNodes, treeID)
        for _, nodeID in ipairs(type(nodes) == 'table' and nodes or {}) do
            local info = call(T.GetNodeInfo, configID, nodeID)
            if type(info) == 'table' and type(info.groupIDs) == 'table' then
                local rank = num(info.ranksPurchased) or num(info.currentRank) or num(info.activeRank) or 0
                for _, groupID in ipairs(info.groupIDs) do
                    local t = byID[groupID]
                    if t then t.spent = t.spent + rank; break end
                end
            end
        end
    end
    return trees
end

-- Role: the owner's saved choice ("/gfp role"), else the tree with the most points, else a class default.
local function detectRole(class)
    local saved = E.db and E.db.questValueRole
    if type(saved) == 'string' and WEIGHTS[saved] then return saved, 'your choice (/gfp role auto to undo)' end
    local trees = traitTrees()
    if trees then
        local best, spread = nil, {}
        for i, t in ipairs(trees) do
            spread[i] = t.spent
            if t.spent > 0 and (not best or t.spent > trees[best].spent) then best = i end
        end
        if best then
            local name = trees[best].name
            local role = (name and TREE_ROLES[name]) or (ROLES[class] and ROLES[class][best])
            if role then return role, 'talents ' .. table.concat(spread, '/') .. (name and (', ' .. name) or '') end
        end
    end
    local group = num(call(GetActiveTalentGroup)) or 1
    local best, bestPoints, bestName, spread = nil, 0, nil, {}
    for tab = 1, math.max(num(call(GetNumTalentTabs)) or 0, 3) do
        local points, name = treePoints(tab, group)
        spread[#spread + 1] = points
        if points > bestPoints then best, bestPoints, bestName = tab, points, name end
    end
    if best then
        local role = (bestName == 'Restoration' and RESTORATION[class]) or (bestName and TREE_ROLES[bestName])
            or (ROLES[class] and ROLES[class][best])
        if role then return role, 'talents ' .. table.concat(spread, '/') .. (bestName and (', ' .. bestName) or '') end
    end
    return DEFAULT_ROLE[class] or 'strength', 'class default (no talent data found)'
end
V.DetectRole = detectRole

local function context(s)
    local _, class = call(UnitClass, 'player')
    class = str(class) or (s and s.class and tostring(s.class):upper()) or 'WARRIOR'
    local level = (s and num(s.level)) or num(call(UnitLevel, 'player')) or 1
    if not roleCache or roleCache.class ~= class then
        local role, source = detectRole(class)
        roleCache = {class = class, role = role, source = source}
    end
    local xpMax = num(call(UnitXPMax, 'player'))
    local maxLevel = num(call(GetMaxPlayerLevel)) or 60
    -- Race for Forever's weapon rules: Skyborne by its race ids (95, 96) whatever the client calls the race.
    local _, raceFile, raceId = call(UnitRace, 'player')
    raceId = num(s and s.raceId) or num(raceId)
    local race = (raceId == 95 or raceId == 96) and 'Skyborne' or str(s and s.race) or str(raceFile)
    return {class = class, level = level, role = roleCache.role, roleSource = roleCache.source, race = race,
        weights = WEIGHTS[roleCache.role], xpMax = (level < maxLevel) and xpMax or nil, skills = s and s.skills or {}}
end

local function emptyLabel(slot)
    local name = SLOT_NAMES[slot] or 'slot'
    return name:find('slot$') and name or (name .. ' slot')
end

-- Score of what the character wears in a slot, and whether the slot is empty.
local function slotScore(slot, weights)
    local key = slot .. ':' .. tostring(weights)
    if slotCache[key] == nil then
        local link = call(GetInventoryItemLink, 'player', slot)
        slotCache[key] = str(link) and {statScore(link, weights) or 0, false} or {0, true}
    end
    return slotCache[key][1], slotCache[key][2]
end

-- One reward item judged as gear for this character: {value 0..1, info, fraction, slot, new, old, why}.
-- {waiting = true} while the client is still loading the item.
local function gearCheck(id, ctx)
    local info = itemInfo(id)
    if not info then return {waiting = true} end
    local d = {info = info, value = 0}
    local slots = info.loc and SLOTS[info.loc]
    if not slots then d.why = 'not gear'; return d end
    if info.class == 4 then
        local need = ARMOR[ctx.class] and ARMOR[ctx.class][info.sub]
        if info.sub ~= 0 and info.loc ~= 'INVTYPE_CLOAK' and (need == nil or ctx.level < need) then
            d.why = 'an armor type you cannot wear'; return d
        end
    elseif info.class == 2 then
        local barred = NO_WEAPONS[ctx.class] and ctx.race and NO_WEAPONS[ctx.class][ctx.race]
        if not (WEAPONS[ctx.class] and WEAPONS[ctx.class][info.sub]) or (barred and barred[info.sub]) then
            d.why = 'a weapon type you cannot use'; return d
        end
    else
        d.why = 'not gear'; return d
    end
    if info.req > ctx.level + 2 then d.why = 'requires level ' .. info.req; return d end
    local new = statScore(info.link, ctx.weights)
    if not new then pending[id] = true; return {waiting = true} end
    local old, empty, target
    if info.loc == 'INVTYPE_2HWEAPON' then
        local main, mainEmpty = slotScore(16, ctx.weights)
        old, empty, target = main + slotScore(17, ctx.weights), mainEmpty, 16
    else
        -- Paired slots (rings, trinkets): compare with an empty one first, else the weaker one.
        for _, slot in ipairs(slots) do
            local score, isEmpty = slotScore(slot, ctx.weights)
            if isEmpty and not empty then
                old, empty, target = 0, true, slot
            elseif not empty and (not old or score < old) then
                old, target = score, slot
            end
        end
    end
    d.new, d.old, d.slot, d.empty = new, old or 0, target or slots[1], empty == true
    if d.empty and new <= 0 then
        -- An item for an empty slot is worth wearing even when its effect (a trinket's "Use:") has no stats to score.
        d.value = 0.3
        d.why = 'fills your empty ' .. emptyLabel(d.slot) .. ' (its effect is not scored)'
    else
        local gain = new - d.old
        if gain <= 0 then d.why = 'not better than what you wear'; return d end
        d.fraction = gain / math.max(d.old, 10)
        d.value = math.min(1, d.fraction * 1.5)
        if d.empty then d.why = 'fills your empty ' .. emptyLabel(d.slot) end
    end
    if info.req > ctx.level then d.value = d.value * 0.6; d.why = 'usable at level ' .. info.req end
    return d
end

-- Gear verdict for any item (used by the quest planner for possible boss-drop upgrades).
function V.GearCheck(id, s)
    return gearCheck(id, context(s))
end

local function professionValue(info, ctx)
    if not info or info.class ~= 9 then return 0 end
    local profession = RECIPE_PROFESSIONS[info.sub]
    if not profession or not ctx.skills[profession] then return 0 end
    local recipe = E.recipes and E.recipes[info.id]
    if recipe and E.Known and E.Known(recipe) == true then return 0 end
    return 0.6, profession
end

-- For quests in the log the client knows the exact rewards; those beat any offline source.
local function liveRewards(quest, s)
    local q = s and s.quests and s.quests[quest]
    if not (type(q) == 'table' and (q.inLog == true or q.inLog == 1)) then return nil end
    local cached = call(C_QuestLog and C_QuestLog.IsQuestDataCached, quest) == true
    local out = {}
    local function items(countFn, itemFn)
        local list = {}
        for slot = 1, num(call(countFn, quest)) or 0 do
            local _, _, count, _, _, itemID = call(itemFn, slot, quest)
            itemID = num(itemID)
            if itemID and itemID > 0 then list[#list + 1] = itemID; list[#list + 1] = num(count) or 1 end
        end
        return #list > 0 and list or nil
    end
    out.i = items(GetNumQuestLogRewards, GetQuestLogRewardInfo)
    out.c = items(GetNumQuestLogChoices, GetQuestLogChoiceInfo)
    local xp = num(call(GetQuestLogRewardXP, quest))
    if xp and (xp > 0 or cached) then out.x = xp end
    local money = num(call(GetQuestLogRewardMoney, quest))
    if money and (money > 0 or cached) then out.m = money end
    if out.i or out.c or out.x or out.m then return out end
end

function V.Score(quest, s)
    if type(quest) ~= 'number' then return nil end
    local ctx = context(s)
    local key = quest .. ':' .. ctx.level .. ':' .. revision
    local hit = cache[key]
    if hit then return hit end
    local offline = rewardData(quest)
    local facts = questFacts(quest)
    local live = liveRewards(quest, s)
    if not offline and not facts and not live then return nil end
    offline = offline or {}
    local rewards = {x = offline.x, m = offline.m, i = offline.i, c = offline.c, u = offline.u}
    if live then
        rewards.x = live.x or rewards.x
        rewards.m = live.m or rewards.m
        if live.i or live.c then rewards.i, rewards.c, rewards.u = live.i, live.c, nil end
    end
    local waiting = false
    local best, bestProf = nil, 0
    local vendor, bestOptionSell = 0, 0
    local items = {}
    -- Fixed rewards all arrive; choices and rewards of unstated kind count as "pick the best one".
    local function consider(list, kind)
        if type(list) ~= 'table' then return end
        for i = 1, #list, 2 do
            local id, count = list[i], list[i + 1] or 1
            local d = gearCheck(id, ctx)
            items[#items + 1] = {kind = kind, id = id, count = count, check = d}
            if d.waiting then
                waiting = true
            else
                if not best or d.value > best.value then best = d end
                local sell = (d.info.sell or 0) * count
                if kind == 'fixed' then vendor = vendor + sell else bestOptionSell = math.max(bestOptionSell, sell) end
                local p, pName = professionValue(d.info, ctx)
                if p > 0 then items[#items].profession = pName end
                if p > bestProf then bestProf = p end
            end
        end
    end
    consider(rewards.i, 'fixed')
    consider(rewards.c, 'choice')
    consider(rewards.u, 'reward')
    local gear = best and best.value or 0
    if gear <= 0 then vendor = vendor + bestOptionSell end
    local xp
    if live and live.x then
        xp = live.x -- already adjusted to the character's level by the client
    else
        xp = V.XPAt(rewards.x or (facts and facts.xp), facts and facts.level, ctx.level)
    end
    local xpShare = (ctx.xpMax and ctx.xpMax > 0 and xp > 0) and xp / ctx.xpMax or 0
    local xpPart = math.min(0.6, xpShare * 3)
    local gold = (rewards.m or (facts and facts.money_copper) or 0) + vendor
    local goldPart = math.min(0.5, gold / (ctx.level * ctx.level * 20))
    local total = gear * 1.0 + xpPart * 0.8 + goldPart * 0.4 + bestProf * 0.6
    local profItem
    for _, entry in ipairs(items) do
        if entry.profession and not profItem then profItem = entry end
    end
    local reason
    if gear >= 0.15 and best and best.empty then
        reason = string.format('Upgrade: %s fills your empty %s.', best.info.name, emptyLabel(best.slot))
    elseif gear >= 0.15 and best then
        reason = string.format('Upgrade: %s for your %s (+%d%%).', best.info.name, SLOT_NAMES[best.slot] or 'gear',
            math.floor((best.fraction or 0) * 100 + 0.5))
    elseif bestProf > 0 and profItem then
        reason = string.format('%s: %s.', profItem.profession, profItem.check.info.name)
    elseif xpShare >= 0.10 then
        reason = string.format('Big XP: %d XP (%d%% of this level).', xp, math.floor(xpShare * 100 + 0.5))
    elseif goldPart >= 0.2 then
        reason = 'Gold: ' .. V.Money(gold) .. ' with rewards.'
    end
    local result = {quest = quest, total = total, bonus = math.floor(math.min(1.5, total) * 200 + 0.5),
        gear = gear, xp = xp, xpShare = xpShare, xpPart = xpPart, gold = gold, goldPart = goldPart, profession = bestProf,
        reason = reason, waiting = waiting, role = ctx.role, roleSource = ctx.roleSource, live = live ~= nil, items = items}
    if not waiting then cache[key] = result end
    return result
end

-- Step order: a bounded bonus for quest steps below the urgent tiers (1100+ stays untouched).
local basePriority = E.Priority
if type(basePriority) == 'function' then
    E.Priority = function(row, s, ...)
        local value = basePriority(row, s, ...)
        if type(value) == 'number' and value < 1100 and type(row) == 'table' and type(row.quest) == 'number' then
            local ok, qv = pcall(V.Score, row.quest, s or E.state)
            if ok and type(qv) == 'table' and qv.bonus > 0 then
                value = math.min(1099, value + qv.bonus)
                row.questValue = qv
                local reason = qv.reason
                if reason then
                    local current = row.recommendationReason
                    if type(current) ~= 'string' then
                        row.recommendationReason = reason
                    elseif not current:find(reason, 1, true) then
                        row.recommendationReason = current .. '\n' .. reason
                    end
                end
            end
        end
        return value
    end
end

-- Quest hubs: valuable quests make a hub worth the trip (called from Q.FindNearbyQuestHub).
local planner = ns.ForeverQuestPlanner
function V.HubBonus(members, s)
    local total = 0
    for id in pairs(members or {}) do
        local ok, qv = pcall(V.Score, id, s)
        if ok and type(qv) == 'table' then total = total + math.min(1.5, qv.total) end
    end
    return math.min(1000, math.floor(total * 500 + 0.5))
end
if planner then planner.HubValueBonus = V.HubBonus end

local events = type(CreateFrame) == 'function' and call(CreateFrame, 'Frame')
if events then
    for _, event in ipairs({'GET_ITEM_INFO_RECEIVED', 'ITEM_DATA_LOAD_RESULT', 'PLAYER_EQUIPMENT_CHANGED',
        'PLAYER_LEVEL_UP', 'CHARACTER_POINTS_CHANGED', 'PLAYER_TALENT_UPDATE', 'SKILL_LINES_CHANGED'}) do
        pcall(events.RegisterEvent, events, event)
    end
    pcall(events.RegisterEvent, events, 'QUEST_LOG_UPDATE')
    -- Items arriving in a burst refresh the values once, half a second after the first.
    local refreshQueued = false
    local function refresh()
        refreshQueued = false
        reset(false)
        dirty()
    end
    events:SetScript('OnEvent', function(_, event, id)
        if event == 'GET_ITEM_INFO_RECEIVED' or event == 'ITEM_DATA_LOAD_RESULT' then
            if type(id) == 'number' and pending[id] then
                pending[id] = nil
                if not refreshQueued then
                    refreshQueued = true
                    if C_Timer and C_Timer.After then C_Timer.After(0.5, refresh) else refresh() end
                end
            end
        elseif event == 'QUEST_LOG_UPDATE' then
            cache = {} -- live rewards may have arrived; GF refreshes on quest events by itself
        else
            reset(event == 'CHARACTER_POINTS_CHANGED' or event == 'PLAYER_TALENT_UPDATE' or event == 'PLAYER_LEVEL_UP')
            dirty()
        end
    end)
end

-- "/gfp value": the quests GF values most among the current steps.
function V.Report()
    local N = ns.NormalUI
    local seen, rows = {}, {}
    for _, row in ipairs(N and N.visible or {}) do
        local quest = type(row) == 'table' and row.quest
        if type(quest) == 'number' and not seen[quest] then
            seen[quest] = true
            local qv = V.Score(quest, E.state)
            if qv then rows[#rows + 1] = {row = row, qv = qv} end
        end
    end
    table.sort(rows, function(a, b) return a.qv.total > b.qv.total end)
    if not ns.Print then return end
    if #rows == 0 then ns.Print('No quest steps to value right now. Open the GF window once.') return end
    ns.Print('Most valuable quests in your GF list (role: ' .. tostring(rows[1].qv.role) .. ', from '
        .. tostring(rows[1].qv.roleSource) .. '):')
    for i = 1, math.min(5, #rows) do
        local r = rows[i]
        local facts = questFacts(r.qv.quest)
        local title = facts and facts.title or ('Quest ' .. r.qv.quest)
        local plain = string.format('%d XP (%d%% of this level)', r.qv.xp, math.floor((r.qv.xpShare or 0) * 100 + 0.5))
        ns.Print(string.format('%d. %s: %s%s', i, title, r.qv.reason or plain, r.qv.waiting and ' (loading item data)' or ''))
    end
    ns.Print('Details for one quest: /gfp value <quest name or ID>')
end

local KIND_LABEL = {fixed = 'always', choice = 'choice', reward = 'reward (kind unknown)'}
-- The item's own "Use:" line from the game's tooltip, so effects GF cannot score are still shown.
local function useText(id)
    local get = C_TooltipInfo and C_TooltipInfo.GetItemByID
    local data = get and call(get, id)
    local lines = type(data) == 'table' and data.lines
    if type(lines) ~= 'table' then return nil end
    for _, line in ipairs(lines) do
        local text = type(line) == 'table' and str(line.leftText)
        if text and text:find('^Use:') then return #text > 110 and (text:sub(1, 107) .. '...') or text end
    end
end
-- "/gfp value <quest>": every reward of one quest, judged against what the character wears.
function V.Detail(query)
    if not ns.Print then return end
    local data = ns.ForeverQuestData and ns.ForeverQuestData.quests or {}
    local quest = tonumber(query)
    if not quest then
        local needle = query:lower()
        for _, row in ipairs(ns.NormalUI and ns.NormalUI.visible or {}) do
            local facts = type(row) == 'table' and row.quest and data[row.quest]
            if facts and facts.title and facts.title:lower():find(needle, 1, true) then quest = row.quest; break end
        end
        if not quest then
            for id, facts in pairs(data) do
                if facts.title and facts.title:lower() == needle then quest = id; break end
            end
        end
    end
    local qv = quest and V.Score(quest, E.state)
    if not qv then ns.Print('No quest found for "' .. tostring(query) .. '".') return end
    local facts = data[quest]
    local share = math.floor((qv.xpShare or 0) * 100 + 0.5)
    ns.Print(string.format('%s (quest %d): %d XP (%d%% of this level), %s in money and sale value%s. Gear judged as %s.',
        facts and facts.title or 'Quest', quest, qv.xp, share, V.Money(qv.gold), qv.live and ', live from your quest log' or '', qv.role))
    if #qv.items == 0 then ns.Print('  No item rewards known.') end
    for _, entry in ipairs(qv.items) do
        local d = entry.check
        local label = KIND_LABEL[entry.kind] or entry.kind
        if d.waiting then
            ns.Print(string.format('  %s: item %d (loading item data, try again in a moment)', label, entry.id))
        else
            local name = d.info.name .. (entry.count > 1 and (' x' .. entry.count) or '')
            local verdict
            if entry.profession then
                verdict = 'a ' .. entry.profession .. ' recipe'
            elseif d.value > 0 and d.empty and not d.fraction then
                verdict = d.why or 'fills an empty slot'
            elseif d.value > 0 then
                verdict = string.format('upgrade for your %s: %.1f vs %s (+%d%%)%s', SLOT_NAMES[d.slot] or 'gear',
                    d.new, d.empty and 'empty' or string.format('%.1f', d.old), math.floor((d.fraction or 0) * 100 + 0.5),
                    d.why and (', ' .. d.why) or '')
            elseif d.new then
                verdict = string.format('%s (%.1f vs %.1f)', d.why or 'no gain', d.new, d.old)
            else
                verdict = d.why or 'not gear'
            end
            local use = useText(entry.id)
            ns.Print(string.format('  %s: %s - %s%s', label, name, verdict, use and (' | ' .. use) or ''))
        end
    end
end
-- "/gfp role [feral|agility|strength|caster|healer|auto]": show or set how gear is judged.
function V.Role(choice)
    if not ns.Print then return end
    if choice and choice ~= '' then
        if choice == 'auto' then
            if E.db then E.db.questValueRole = nil end
        elseif WEIGHTS[choice] then
            if not E.db then ns.Print('Grinding Forever has not finished loading.') return end
            E.db.questValueRole = choice
        else
            ns.Print('Use /gfp role feral, agility, strength, caster, healer or auto.') return
        end
        reset(true)
        dirty()
    end
    local ctx = context(E.state)
    ns.Print('Gear is judged as ' .. ctx.role .. ', from ' .. tostring(ctx.roleSource) .. '.')
end
local slash = SlashCmdList and SlashCmdList.GRINDINGFOREVERLIVE
if type(slash) == 'function' then
    SlashCmdList.GRINDINGFOREVERLIVE = function(message, ...)
        if type(message) == 'string' then
            local lower = message:lower()
            if lower:match('^%s*value%s*$') then V.Report(); return end
            local detail = message:match('^%s*[Vv][Aa][Ll][Uu][Ee]%s+(.-)%s*$')
            if detail and detail ~= '' then V.Detail(detail); return end
            local role = lower:match('^%s*role%s*(%a*)%s*$')
            if role then V.Role(role); return end
        end
        return slash(message, ...)
    end
end
