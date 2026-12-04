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

-- Gear is judged with the weights of the character's spec (PlanData.statWeights, worked out from Wowhead's
-- Forever stat priority guides; facts only). These role weights are the fallback, and what "/gfp role" picks.
-- Per point on the item; hit, crit, haste, expertise, dodge, parry and block per 1% (as Forever gear shows them).
-- Stamina and Armor keep a share because survival and less downtime are why gear matters while leveling.
local WEIGHTS = {
    agility = {AGI = 1.0, STR = 0.45, STA = 0.5, AP = 0.43, RAP = 0.37, HIT = 26, CRIT = 14, HASTE = 13, EXP = 20,
        WSKILL = 12, ARMOR = 0.02, INT = 0.2, SPI = 0.1, DPS = 10, RDPS = 8},
    strength = {STR = 1.0, AGI = 0.8, STA = 0.5, AP = 0.42, HIT = 30, EXP = 22, CRIT = 15.7, HASTE = 15.4, WSKILL = 13.3,
        ARMOR = 0.02, DEF = 0.2, DPS = 5.8, RDPS = 0.3},
    feral = {AGI = 1.0, STR = 1.0, AP = 0.5, FAP = 0.5, CRIT = 16, HIT = 15, EXP = 12, HASTE = 10, DPS = 3, STA = 0.7,
        ARMOR = 0.03, INT = 0.1, SPI = 0.1},
    caster = {SP = 1.0, SPELLDMG = 1.0, FIRE = 0.5, FROST = 0.5, SHADOW = 0.5, NATURE = 0.5, ARCANE = 0.5, SPELLHIT = 11,
        HIT = 11, SPELLCRIT = 9, CRIT = 9, HASTE = 7, PIERCE = 0.6, INT = 0.4, SPI = 0.3, MP5 = 0.8, STA = 0.5,
        ARMOR = 0.005, RDPS = 5},
    healer = {HEAL = 1.0, SP = 1.0, SPELLDMG = 0.4, INT = 0.7, SPI = 0.5, MP5 = 1.5, SPELLCRIT = 8, CRIT = 8, HASTE = 7,
        STA = 0.4, ARMOR = 0.005, RDPS = 5},
    tank = {STA = 1.2, DEF = 1.0, ARMOR = 0.06, AGI = 0.9, STR = 0.8, AP = 0.4, EXP = 25, HIT = 13, CRIT = 7.5, HASTE = 4.5,
        BLOCKVAL = 0.5, BLOCK = 5, PARRY = 6, DODGE = 6, DPS = 3, RDPS = 0.3},
    spelltank = {STA = 1.2, SP = 1.0, SPELLDMG = 1.0, HOLY = 0.9, HIT = 21, DEF = 1.0, ARMOR = 0.06, EXP = 15, AGI = 0.6,
        BLOCK = 5, PARRY = 5, DODGE = 5, CRIT = 12, SPELLCRIT = 12, SPELLHIT = 9, HASTE = 7, STR = 0.3, INT = 0.3,
        BLOCKVAL = 0.3, MP5 = 0.4, DPS = 1.5},
}
V.WEIGHTS = WEIGHTS
local STAT_KEYS = {
    ITEM_MOD_AGILITY_SHORT = 'AGI', ITEM_MOD_STRENGTH_SHORT = 'STR', ITEM_MOD_STAMINA_SHORT = 'STA',
    ITEM_MOD_INTELLECT_SHORT = 'INT', ITEM_MOD_SPIRIT_SHORT = 'SPI', ITEM_MOD_ATTACK_POWER_SHORT = 'AP',
    ITEM_MOD_RANGED_ATTACK_POWER_SHORT = 'RAP', ITEM_MOD_FERAL_ATTACK_POWER_SHORT = 'FAP',
    ITEM_MOD_CRIT_RATING_SHORT = 'CRIT', ITEM_MOD_CRIT_MELEE_RATING_SHORT = 'CRIT', ITEM_MOD_CRIT_RANGED_RATING_SHORT = 'CRIT',
    ITEM_MOD_HIT_RATING_SHORT = 'HIT', ITEM_MOD_HIT_MELEE_RATING_SHORT = 'HIT', ITEM_MOD_HIT_RANGED_RATING_SHORT = 'HIT',
    ITEM_MOD_CRIT_SPELL_RATING_SHORT = 'SPELLCRIT', ITEM_MOD_HIT_SPELL_RATING_SHORT = 'SPELLHIT',
    ITEM_MOD_HASTE_RATING_SHORT = 'HASTE', ITEM_MOD_HASTE_SPELL_RATING_SHORT = 'HASTE', ITEM_MOD_HASTE_MELEE_RATING_SHORT = 'HASTE',
    ITEM_MOD_EXPERTISE_RATING_SHORT = 'EXP', ITEM_MOD_SPELL_PENETRATION_SHORT = 'PIERCE',
    ITEM_MOD_SPELL_POWER_SHORT = 'SP', ITEM_MOD_SPELL_DAMAGE_DONE_SHORT = 'SPELLDMG', ITEM_MOD_SPELL_HEALING_DONE_SHORT = 'HEAL',
    ITEM_MOD_MANA_REGENERATION_SHORT = 'MP5', ITEM_MOD_DEFENSE_SKILL_RATING_SHORT = 'DEF',
    ITEM_MOD_DODGE_RATING_SHORT = 'DODGE', ITEM_MOD_PARRY_RATING_SHORT = 'PARRY', ITEM_MOD_BLOCK_RATING_SHORT = 'BLOCK',
    ITEM_MOD_BLOCK_VALUE_SHORT = 'BLOCKVAL',
    ITEM_MOD_ARMOR_SHORT = 'ARMOR', RESISTANCE0_NAME = 'ARMOR', ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 'DPS',
}
-- Forever's own stats (school damage, weapon skill, spell piercing) may come under names this client build chose:
-- recognised by words in the stat's name or its label, once per name. Resistances never count.
local STAT_WORDS = {
    {'EXPERTISE', 'EXP'}, {'HASTE', 'HASTE'}, {'PIERC', 'PIERCE'}, {'PENETRAT', 'PIERCE'}, {'WEAPON SKILL', 'WSKILL'},
    {'WEAPON_SKILL', 'WSKILL'}, {'BLOCK VALUE', 'BLOCKVAL'}, {'BLOCK_VALUE', 'BLOCKVAL'}, {'FIRE', 'FIRE'},
    {'FROST', 'FROST'}, {'SHADOW', 'SHADOW'}, {'NATURE', 'NATURE'}, {'ARCANE', 'ARCANE'}, {'HOLY', 'HOLY'},
}
local statCodes = {}
local function statCode(key)
    local code = STAT_KEYS[key] or statCodes[key]
    if code ~= nil then return code or nil end
    local label = _G and type(_G[key]) == 'string' and _G[key] or ''
    local text = (key .. ' ' .. label):upper()
    code = false
    if not text:find('RESIST', 1, true) then
        for _, pair in ipairs(STAT_WORDS) do
            if text:find(pair[1], 1, true) then code = pair[2]; break end
        end
    end
    statCodes[key] = code
    return code or nil
end
-- Stats Forever gear shows as percent. A value above PERCENT_GUARD is read as a rating instead (unverified in game).
local PERCENT = {HIT = true, CRIT = true, SPELLHIT = true, SPELLCRIT = true, HASTE = true, EXP = true, DODGE = true,
    PARRY = true, BLOCK = true}
local PERCENT_GUARD, RATING_PER_PERCENT = 6, 14
-- Talent trees in the game's order per class, and the fallback role of each.
local SPECS = {
    WARRIOR = {'Arms', 'Fury', 'Protection'}, PALADIN = {'Holy', 'Protection', 'Retribution'},
    HUNTER = {'Beast Mastery', 'Marksmanship', 'Survival'}, ROGUE = {'Assassination', 'Combat', 'Subtlety'},
    PRIEST = {'Discipline', 'Holy', 'Shadow'}, SHAMAN = {'Elemental', 'Enhancement', 'Restoration'},
    MAGE = {'Arcane', 'Fire', 'Frost'}, WARLOCK = {'Affliction', 'Demonology', 'Destruction'},
    DRUID = {'Balance', 'Feral', 'Restoration'},
}
local ROLES = {
    WARRIOR = {'strength', 'strength', 'tank'}, PALADIN = {'healer', 'spelltank', 'strength'},
    HUNTER = {'agility', 'agility', 'agility'}, ROGUE = {'agility', 'agility', 'agility'},
    PRIEST = {'healer', 'healer', 'caster'}, SHAMAN = {'caster', 'strength', 'healer'},
    MAGE = {'caster', 'caster', 'caster'}, WARLOCK = {'caster', 'caster', 'caster'},
    DRUID = {'caster', 'feral', 'healer'},
}
-- Before any talent points (owner, 2026-12-04): just armor and weapon DPS, plus spell damage for mana users.
local MANA_CASTERS = {PALADIN = true, PRIEST = true, SHAMAN = true, MAGE = true, WARLOCK = true, DRUID = true}
local WAND_USERS = {PRIEST = true, MAGE = true, WARLOCK = true}
local levelingCache = {}
local function levelingWeights(class)
    if not levelingCache[class] then
        local w = {ARMOR = 0.1, DPS = 10, RDPS = 1}
        if class == 'HUNTER' then w.DPS, w.RDPS = 3, 10 end
        if WAND_USERS[class] then w.DPS, w.RDPS = 0, 10 end
        if MANA_CASTERS[class] then w.SP, w.SPELLDMG = 2, 2 end
        levelingCache[class] = w
    end
    return levelingCache[class]
end
V.LevelingWeights = levelingWeights
local TREE_ALIASES = {['Feral Combat'] = 'Feral'}
local function specIndex(class, name)
    name = name and (TREE_ALIASES[name] or name)
    for i, spec in ipairs(SPECS[class] or {}) do
        if spec == name then return i end
    end
end
local KNOWN_TREE = {}
for _, list in pairs(SPECS) do for _, name in ipairs(list) do KNOWN_TREE[name] = true end end
KNOWN_TREE['Feral Combat'] = true
-- Armor subclass -> level the class can wear it (nil = never). Subclass 0 (rings, necks, trinkets) is open to all.
local ARMOR = {
    WARRIOR = {[1] = 0, [2] = 0, [3] = 0, [4] = 40, [6] = 0}, PALADIN = {[1] = 0, [2] = 0, [3] = 0, [4] = 40, [6] = 0, [7] = 0},
    HUNTER = {[1] = 0, [2] = 0, [3] = 40}, ROGUE = {[1] = 0, [2] = 0}, PRIEST = {[1] = 0},
    SHAMAN = {[1] = 0, [2] = 0, [3] = 40, [6] = 0, [9] = 0}, MAGE = {[1] = 0}, WARLOCK = {[1] = 0},
    DRUID = {[1] = 0, [2] = 0, [8] = 0},
}
local function set(list) local out = {} for _, v in ipairs(list) do out[v] = true end return out end
local TANK_ROLES, BODY_ARMOR = set({'tank', 'spelltank'}), set({1, 2, 3, 4}) -- cloth, leather, mail, plate
-- The heaviest body armor type (1 cloth .. 4 plate) the class wears from the start. Armor learned later (plate or
-- mail at 40) doesn't count: good mail keeps dropping after 40 and plate is scarce early (owner, 2026-12-04).
local function startingArmor(class)
    local best = 0
    for sub, need in pairs(ARMOR[class] or {}) do
        if BODY_ARMOR[sub] and need == 0 and sub > best then best = sub end
    end
    return best
end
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

local cache, slotCache, statCache, pending, requested = {}, {}, {}, {}, {}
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
    cache, slotCache, statCache = {}, {}, {}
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

-- A weapon's damage per second from its tooltip, when the item's stats leave it out.
local function tooltipDPS(link)
    local get = C_TooltipInfo and C_TooltipInfo.GetHyperlink
    local data = get and call(get, link)
    for _, line in ipairs(type(data) == 'table' and type(data.lines) == 'table' and data.lines or {}) do
        local text = type(line) == 'table' and str(line.leftText)
        local dps = text and text:match('%(([%d%.,]+) damage per second%)')
        if dps then return tonumber((dps:gsub(',', '.'))) end
    end
end
-- An item's stats as GF's codes ({STR = 4, DPS = 12.1, ...}), cached until gear or talents change.
local function statTable(link)
    if not link then return nil end
    local hit = statCache[link]
    if hit ~= nil then return hit or nil end
    local get = (C_Item and C_Item.GetItemStats) or GetItemStats
    local stats = call(get, link)
    if type(stats) ~= 'table' then return nil end
    local out = {}
    for key, value in pairs(stats) do
        local code = type(key) == 'string' and type(value) == 'number' and statCode(key)
        if code then
            if PERCENT[code] and value > PERCENT_GUARD then value = value / RATING_PER_PERCENT end
            out[code] = (out[code] or 0) + value
        end
    end
    local id = tonumber(tostring(link):match('item:(%d+)'))
    local class = id and select(12, call(C_Item and C_Item.GetItemInfo or GetItemInfo, id))
    if not out.DPS and class == 2 then out.DPS = tooltipDPS(link) end
    statCache[link] = out
    return out
end
V.StatTable = statTable
local function weightOf(weights, code, ranged)
    if code == 'DPS' and ranged then return weights.RDPS or 0 end
    return weights[code] or 0
end
local function statScore(link, weights, ranged)
    local stats = statTable(link)
    if not stats then return nil end
    local total = 0
    for code, value in pairs(stats) do total = total + weightOf(weights, code, ranged) * value end
    return total
end
V.StatScore = statScore
local RANGED_LOC = {INVTYPE_RANGED = true, INVTYPE_RANGEDRIGHT = true, INVTYPE_THROWN = true}

-- Both talent setups (dual spec) and what the character wears in each (owner, 2026-12-03: "know what spec(s) a player
-- is and what gear they use for those builds"; off-spec gear advice).
local Spec = {}
function Spec.active()
    local S = C_SpecializationInfo
    return num(type(S) == 'table' and call(S.GetActiveSpecGroup)) or num(call(GetActiveTalentGroup)) or 1
end
function Spec.count()
    local S = C_SpecializationInfo
    return num(type(S) == 'table' and call(S.GetNumSpecGroups)) or num(call(GetNumTalentGroups)) or 1
end

-- Points spent in one talent tree, and the tree's name. Client builds differ in where
-- GetTalentTabInfo puts "points spent" and whether the talent group is passed, so try the
-- known shapes, then fall back to adding up talent ranks.
local function treePoints(tab, group)
    local points, name = 0, nil
    -- The other talent setup is only asked for by number (the plain call answers for the active one).
    local other = group and group ~= Spec.active()
    for _, args in ipairs(other and {{tab, false, false, group}} or {{tab}, {tab, false, false, group}}) do
        local a, b, c, d, e, f, g = call(GetTalentTabInfo, unpack(args))
        name = name or (str(a) and KNOWN_TREE[a] and a) or (str(b) and KNOWN_TREE[b] and b) or str(a)
        local values = {c, e, f, d, g}
        for i = 1, 5 do
            local n = num(values[i])
            if n and n >= 1 and n <= 61 and n % 1 == 0 then points = math.max(points, n); break end
        end
        if points > 0 then break end
    end
    if points == 0 then
        for _, args in ipairs(other and {{false, false, group}} or {{}, {false, false, group}}) do
            local count = num(call(GetNumTalents, tab, unpack(args))) or (not other and num(call(GetNumTalents, tab))) or 0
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
local function traitTrees(group)
    local T, CT = C_Traits, C_ClassTalents
    if type(T) ~= 'table' or type(CT) ~= 'table' then return nil end
    local S = C_SpecializationInfo
    local other = group and group ~= Spec.active()
    local configID = other and type(S) == 'table' and num(call(S.GetCombatConfigIDForSpecGroup, group))
    if other and not configID then return nil end
    configID = configID or num(call(CT.GetActiveConfigID))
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
    return trees, configID, treeID
end

-- Talents with points among `wanted` (a set of names), in the given talent setup: name -> true.
function Spec.ranked(group, wanted)
    local found = {}
    local trees, configID, treeID = traitTrees(group)
    local T = C_Traits
    if trees and configID and treeID then
        for _, nodeID in ipairs(call(T.GetTreeNodes, treeID) or {}) do
            local info = call(T.GetNodeInfo, configID, nodeID)
            local rank = type(info) == 'table' and (num(info.ranksPurchased) or num(info.currentRank) or 0) or 0
            local entry = rank > 0 and (type(info.activeEntry) == 'table' and num(info.activeEntry.entryID) or (type(info.entryIDs) == 'table' and num(info.entryIDs[1])))
            local e = entry and call(T.GetEntryInfo, configID, entry)
            local def = type(e) == 'table' and num(e.definitionID) and call(T.GetDefinitionInfo, e.definitionID)
            local spell = type(def) == 'table' and num(def.spellID)
            local name = type(def) == 'table' and str(def.overrideName)
                or spell and (str(call(C_Spell and C_Spell.GetSpellName, spell)) or str(call(GetSpellInfo, spell)))
            if name and wanted[name] then found[name] = true end
        end
        return found
    end
    group = group or Spec.active()
    for tab = 1, math.max(num(call(GetNumTalentTabs)) or 0, 3) do
        for i = 1, num(call(GetNumTalents, tab, false, false, group)) or num(call(GetNumTalents, tab)) or 0 do
            local name, _, _, _, rank = call(GetTalentInfo, tab, i, false, false, group)
            if str(name) and wanted[name] and (num(rank) or 0) > 0 then found[name] = true end
        end
    end
    return found
end

-- Feral is both forms; talents only suggest one (owner, 2026-12-04). Points in Primal Bite lean bear, in Shifting Power
-- cat (owner, 2026-12-03). With both or neither: nil, judged with weights for both forms.
local FERAL_TALENTS = {['Primal Bite'] = 'bear', ['Shifting Power'] = 'cat'}
function Spec.feralForm(group)
    local found = Spec.ranked(group, FERAL_TALENTS)
    local bear, cat = found['Primal Bite'], found['Shifting Power']
    if bear and not cat then return 'bear' end
    if cat and not bear then return 'cat' end
end

-- The talent tree with the most points: its place in the class's tree order, the spread and the tree's name.
local function bestTree(group)
    local trees = traitTrees(group)
    if trees then
        local best, spread = nil, {}
        for i, t in ipairs(trees) do
            spread[i] = t.spent
            if t.spent > 0 and (not best or t.spent > trees[best].spent) then best = i end
        end
        if best then return best, spread, trees[best].name end
    end
    group = group or Spec.active()
    local best, bestPoints, bestName, spread = nil, 0, nil, {}
    for tab = 1, math.max(num(call(GetNumTalentTabs)) or 0, 3) do
        local points, name = treePoints(tab, group)
        spread[#spread + 1] = points
        if points > bestPoints then best, bestPoints, bestName = tab, points, name end
    end
    return best, spread, bestName
end

-- Spec and role: the tree with the most points, else the class's usual leveling spec.
-- The owner's saved role ("/gfp role") replaces the spec's weights.
local function detectRole(class, group)
    local best, spread, name = bestTree(group)
    local index = best and (specIndex(class, name) or best)
    local source = best and ('talents ' .. table.concat(spread, '/') .. (name and (', ' .. name) or ''))
    local saved = not group and E.db and E.db.questValueRole
    if type(saved) == 'string' and WEIGHTS[saved] then return saved, 'your choice (/gfp role auto to undo)', nil end
    if not (index and ROLES[class] and ROLES[class][index]) then
        return 'leveling', 'no talent points yet: armor, weapon DPS' .. (MANA_CASTERS[class] and ' and spell damage' or ''), nil, nil, false
    end
    local spec = SPECS[class] and SPECS[class][index]
    local role = ROLES[class] and ROLES[class][index] or 'strength'
    local form = class == 'DRUID' and spec == 'Feral' and Spec.feralForm(group) or nil
    if form == 'bear' then role = 'tank' end
    return role, source, spec, form, true
end
V.DetectRole = detectRole

local function specWeights(class, spec)
    local data = ns.PlanData and ns.PlanData.statWeights
    local byClass = spec and type(data) == 'table' and data[class]
    return type(byClass) == 'table' and type(byClass[spec]) == 'table' and byClass[spec] or nil
end

-- A feral druid whose talents lean neither way plays both forms: the cat and bear weights, averaged.
local feralBlend
local function feralWeights()
    if not feralBlend then
        local cat, bear = specWeights('DRUID', 'Feral') or WEIGHTS.feral, WEIGHTS.tank
        feralBlend = {}
        for _, list in ipairs({cat, bear}) do
            for code in pairs(list) do feralBlend[code] = ((cat[code] or 0) + (bear[code] or 0)) / 2 end
        end
    end
    return feralBlend
end
V.FeralWeights = feralWeights

-- The weights a spec is judged by; nil means "use the role's weights" (a bear leans on the tank weights).
local function judgedWeights(class, spec, form)
    if form == 'bear' then return nil end
    if class == 'DRUID' and spec == 'Feral' and not form then return feralWeights() end
    return specWeights(class, spec)
end

local function context(s)
    local _, class = call(UnitClass, 'player')
    class = str(class) or (s and s.class and tostring(s.class):upper()) or 'WARRIOR'
    local level = (s and num(s.level)) or num(call(UnitLevel, 'player')) or 1
    if not roleCache or roleCache.class ~= class then
        local role, source, spec, form = detectRole(class)
        local weights = judgedWeights(class, spec, form)
        roleCache = {class = class, role = role, source = source, spec = weights and spec or nil,
            label = spec and (spec .. (form and (' (' .. form .. ')') or '')) or role,
            -- "Protection Paladin", "Feral Druid (bear)", or just the class when the owner chose a role by hand.
            heading = (spec and (spec .. ' ') or '') .. class:sub(1, 1) .. class:sub(2):lower() .. (form and (' (' .. form .. ')') or ''),
            weights = weights or (role == 'leveling' and levelingWeights(class)) or WEIGHTS[role] or WEIGHTS.strength}
    end
    local xpMax = num(call(UnitXPMax, 'player'))
    local maxLevel = num(call(GetMaxPlayerLevel)) or 60
    -- Race for Forever's weapon rules: Skyborne by its race ids (95, 96) whatever the client calls the race.
    local _, raceFile, raceId = call(UnitRace, 'player')
    raceId = num(s and s.raceId) or num(raceId)
    local race = (raceId == 95 or raceId == 96) and 'Skyborne' or str(s and s.race) or str(raceFile)
    return {class = class, level = level, role = roleCache.role, roleSource = roleCache.source, race = race,
        spec = roleCache.spec, label = roleCache.label, heading = roleCache.heading, weights = roleCache.weights, xpMax = (level < maxLevel) and xpMax or nil, skills = s and s.skills or {}}
end

local function emptyLabel(slot)
    local name = SLOT_NAMES[slot] or 'slot'
    return name:find('slot$') and name or (name .. ' slot')
end

-- Score of what the character wears in a slot, and whether the slot is empty.
local function slotScore(slot, weights, gear)
    local key = slot .. ':' .. tostring(weights) .. ':' .. tostring(gear)
    if slotCache[key] == nil then
        local link
        if gear then link = gear[slot] else link = call(GetInventoryItemLink, 'player', slot) end
        slotCache[key] = str(link) and {statScore(link, weights, slot == 18) or 0, false} or {0, true}
    end
    return slotCache[key][1], slotCache[key][2]
end

-- Whether the main hand holds a two-handed weapon (cached with the slot scores; unknown counts as no).
local function wieldsTwoHander(gear)
    local key = 'twoHander:' .. tostring(gear)
    if slotCache[key] == nil then
        local link = gear and str(gear[16])
        local id = link and tonumber(link:match('item:(%d+)')) or (not gear and call(GetInventoryItemID, 'player', 16))
        local main = id and itemInfo(id)
        slotCache[key] = main and main.loc == 'INVTYPE_2HWEAPON' or false
    end
    return slotCache[key]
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
        -- Tanks keep the heaviest armor type they can wear (owner, 2026-12-04: Protection paladin offered cloth over mail).
        if TANK_ROLES[ctx.role] and BODY_ARMOR[info.sub] and info.loc ~= 'INVTYPE_CLOAK' and info.sub < startingArmor(ctx.class) then
            d.why = 'lighter armor than you can wear (tanks keep their armor type)'; return d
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
    -- An off-hand item can't be worn beside a two-handed weapon (owner, 2026-12-03: a feral druid was offered off-hands).
    if slots[1] == 17 and wieldsTwoHander(ctx.gear) then d.why = 'you wield a two-handed weapon'; return d end
    local new = statScore(info.link, ctx.weights, RANGED_LOC[info.loc])
    if not new then pending[id] = true; return {waiting = true} end
    local old, empty, target
    if info.loc == 'INVTYPE_2HWEAPON' then
        local main, mainEmpty = slotScore(16, ctx.weights, ctx.gear)
        old, empty, target = main + slotScore(17, ctx.weights, ctx.gear), mainEmpty, 16
    else
        -- Paired slots (rings, trinkets): compare with an empty one first, else the weaker one.
        for _, slot in ipairs(slots) do
            local score, isEmpty = slotScore(slot, ctx.weights, ctx.gear)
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

-- How a stat change reads under a reward: "+3.4 weapon DPS", "+1% hit", "-2 Agility".
local STAT_LABELS = {
    AGI = 'Agility', STR = 'Strength', STA = 'Stamina', INT = 'Intellect', SPI = 'Spirit', AP = 'attack power',
    RAP = 'ranged attack power', FAP = 'feral attack power', DPS = 'weapon DPS', HIT = 'hit', CRIT = 'crit',
    SPELLHIT = 'spell hit', SPELLCRIT = 'spell crit', HASTE = 'haste', EXP = 'expertise', WSKILL = 'weapon skill',
    PIERCE = 'spell piercing', SP = 'spell power', SPELLDMG = 'spell damage', HEAL = 'healing', FIRE = 'fire damage',
    FROST = 'frost damage', SHADOW = 'shadow damage', NATURE = 'nature damage', ARCANE = 'arcane damage',
    HOLY = 'holy damage', MP5 = 'mana per 5 sec', DEF = 'defense', DODGE = 'dodge', PARRY = 'parry', BLOCK = 'block',
    BLOCKVAL = 'block value', ARMOR = 'armor',
}
local KEY_STATS = 3
local function statLine(code, delta)
    local sign = delta > 0 and '+' or '-'
    local size = math.abs(delta)
    if PERCENT[code] then return string.format('%s%g%% %s', sign, math.floor(size * 10 + 0.5) / 10, STAT_LABELS[code]) end
    if code == 'DPS' then return string.format('%s%.1f %s', sign, size, STAT_LABELS[code]) end
    return string.format('%s%d %s', sign, math.floor(size + 0.5), STAT_LABELS[code] or code)
end
local function wornStats(slot, gear)
    local link
    if gear then link = str(gear[slot]) else link = str(call(GetInventoryItemLink, 'player', slot)) end
    return link and statTable(link) or {}
end

-- One reward compared with what the character wears: the gear verdict plus its key stat changes, the ones that
-- weigh most for this spec first ({text, up} each; up = true for a gain).
local function compare(id, ctx)
    local d = gearCheck(id, ctx)
    if d.waiting or not d.new then return d end
    local new = statTable(d.info.link) or {}
    local old = {}
    local worn = d.info.loc == 'INVTYPE_2HWEAPON' and {16, 17} or (not d.empty and {d.slot}) or {}
    for _, slot in ipairs(worn) do
        for code, value in pairs(wornStats(slot, ctx.gear)) do old[code] = (old[code] or 0) + value end
    end
    local ranged = RANGED_LOC[d.info.loc]
    local changes = {}
    for _, list in ipairs({new, old}) do
        for code in pairs(list) do
            local delta = (new[code] or 0) - (old[code] or 0)
            local weight = weightOf(ctx.weights, code, ranged)
            if not changes[code] and math.abs(delta) >= 0.05 and STAT_LABELS[code] then
                changes[code] = {code = code, delta = delta, worth = math.abs(delta * weight)}
            end
        end
    end
    local list = {}
    for _, c in pairs(changes) do list[#list + 1] = c end
    table.sort(list, function(a, b) return a.worth > b.worth end)
    d.lines = {}
    for i, c in ipairs(list) do d.lines[i] = {text = statLine(c.code, c.delta), up = c.delta > 0} end
    d.heading = ctx.heading
    d.percent = (d.fraction and not d.empty) and math.floor(d.fraction * 100 + 0.5) or nil -- an empty slot has no "before"
    d.upgrade = d.value > 0
    return d
end
function V.Compare(id, s) return compare(id, context(s)) end

-- The character's other spec as a gear context: its weights and the gear GF saw worn in it (nil while GF has not
-- seen it: then current gear). nil without a second spec, or when both specs value the same stats.
function Spec.offContext(s)
    local base = context(s)
    if Spec.count() < 2 then return nil end
    local other = Spec.active() == 1 and 2 or 1
    local c = roleCache
    if not c.off or c.off.group ~= other then
        local role, _, spec, form, talented = detectRole(base.class, other)
        local weights = judgedWeights(base.class, spec, form)
        c.off = {group = other, role = role, talented = talented, weights = weights or (role == 'leveling' and levelingWeights(base.class)) or WEIGHTS[role] or WEIGHTS.strength,
            label = spec and (spec .. (form and (' (' .. form .. ')') or '')) or role}
    end
    if not c.off.talented or c.off.weights == base.weights then return nil end
    local ctx = {}
    for k, v in pairs(base) do ctx[k] = v end
    local saved = E.db and type(E.db.specGear) == 'table' and E.db.specGear[other]
    ctx.weights, ctx.role, ctx.label, ctx.offSpec = c.off.weights, c.off.role, c.off.label, true
    ctx.gear = type(saved) == 'table' and next(saved) and saved or nil
    return ctx
end
-- A reward judged for the other spec, as V.Compare plus `label` (the spec) and `current` (compared with current gear).
function V.OffSpec(id, s)
    local ctx = Spec.offContext(s)
    if not ctx then return nil end
    local d = compare(id, ctx)
    d.label, d.current = ctx.label, ctx.gear == nil
    return d
end
-- What GF found: {active = label, off = label or nil}.
function V.Specs(s)
    local base, off = context(s), Spec.offContext(s)
    return {active = base.label, off = off and off.label or nil}
end

-- What the character wears now is the gear of the active spec (kept while it is active).
function Spec.snapshot()
    local db = E.db
    if type(db) ~= 'table' then return end
    db.specGear = type(db.specGear) == 'table' and db.specGear or {}
    local worn = {}
    for slot = 1, 18 do
        local link = str(call(GetInventoryItemLink, 'player', slot))
        if link then worn[slot] = link end
    end
    db.specGear[Spec.active()] = worn
end
V.SnapshotGear = Spec.snapshot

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
        reason = reason, waiting = waiting, role = ctx.spec or ctx.role, roleSource = ctx.roleSource, live = live ~= nil, items = items}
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

-- Quest rewards in the game's quest window (owner, 2026-12-02): GF's green arrow and the gain on every reward that
-- is an upgrade, GF's advice in its note under the window, and the key stat changes in the reward's tooltip.
-- Shown when a quest is offered and when it is handed in. GF never picks a reward.
do
    local ARROW = 'Interface\\AddOns\\GrindingForever\\Media\\UpgradeArrow'
    local OFF_COLOR = '|cff6eaaff'
    local RETRIES, RETRY_SECONDS = 8, 0.4
    local tries, queued = 0, false

    -- The reward buttons: the game's shared reward frame (quest giver and classic quest log), plus, for the quest log,
    -- the map's quest details while they are on screen and the older quest log's own buttons.
    local function rewardButtons(inLog)
        local list, frames = {}, {_G.QuestInfoRewardsFrame}
        local map = inLog and _G.MapQuestInfoRewardsFrame
        if type(map) == 'table' and call(map.IsVisible, map) == true then frames[2] = map end
        for _, frame in ipairs(frames) do
            if type(frame) == 'table' and type(frame.RewardButtons) == 'table' then
                for _, b in ipairs(frame.RewardButtons) do list[#list + 1] = b end
            end
        end
        if #list == 0 then
            for i = 1, 10 do
                local b = _G['QuestInfoRewardsFrameQuestInfoItem' .. i] or _G['QuestInfoItem' .. i] or (inLog and _G['QuestLogItem' .. i])
                if b then list[#list + 1] = b end
            end
        end
        return list
    end
    local function badge(b)
        if b.gfBadge then return b.gfBadge end
        local name = b.GetName and b:GetName()
        local icon = b.Icon or (name and _G[name .. 'IconTexture']) or b
        local arrow = b:CreateTexture(nil, 'OVERLAY', nil, 7)
        arrow:SetTexture(ARROW)
        arrow:SetSize(16, 16)
        arrow:SetPoint('TOPRIGHT', icon, 'TOPRIGHT', 4, 4)
        local gain = b:CreateFontString(nil, 'OVERLAY', 'NumberFontNormalSmall')
        gain:SetPoint('BOTTOMLEFT', icon, 'BOTTOMLEFT', 1, 2)
        gain:SetTextColor(0.25, 1, 0.35)
        b.gfBadge = {arrow = arrow, gain = gain}
        return b.gfBadge
    end
    local function clearButton(b)
        b.gfCompare = nil
        if b.gfBadge then b.gfBadge.arrow:Hide(); b.gfBadge.gain:SetText('') end
    end

    local function gainText(d)
        local parts = {}
        for i, line in ipairs(d.lines or {}) do if i <= KEY_STATS then parts[i] = line.text end end
        local head = d.percent and ('+' .. d.percent .. '%') or nil
        if not head and #parts == 0 then return '' end
        return ' (' .. (head or '') .. ((head and #parts > 0) and ': ' or '') .. table.concat(parts, ', ') .. ')'
    end
    local function upgradeText(d)
        local where = d.empty and ('fills your empty ' .. emptyLabel(d.slot)) or ('upgrade for your ' .. (SLOT_NAMES[d.slot] or 'gear'))
        local late = d.why and d.why:find('usable at level', 1, true) and (' ' .. d.why:gsub('^u', 'U') .. '.') or ''
        return where .. gainText(d) .. '.' .. late
    end
    -- GF's advice: the choice to pick (or that none is an upgrade, then the one that sells for most), and any
    -- reward that always comes with the quest and is an upgrade.
    -- In the quest log nothing is picked yet: "At the turn-in, pick ...".
    local function adviceText(choices, fixed, inLog)
        local out = {}
        table.sort(choices, function(a, b) return a.value > b.value end)
        if choices[1] and choices[1].upgrade then
            out[1] = (inLog and 'At the turn-in, pick ' or 'Pick ') .. choices[1].info.name .. ': ' .. upgradeText(choices[1])
            for i = 2, #choices do
                if choices[i].upgrade then out[#out + 1] = 'Also an upgrade: ' .. choices[i].info.name .. gainText(choices[i]) .. '.' end
            end
        elseif choices[1] then
            local best
            for _, d in ipairs(choices) do
                if (d.info.sell or 0) > 0 and (not best or d.info.sell > best.info.sell) then best = d end
            end
            out[1] = 'No reward is an upgrade for you.'
                .. (best and (' Sells for most: ' .. best.info.name .. ' (' .. V.Money(best.info.sell) .. ').') or '')
        end
        for _, d in ipairs(fixed) do
            if d.upgrade then out[#out + 1] = d.info.name .. ' comes with the quest: ' .. upgradeText(d) end
        end
        -- The other spec (blue, no arrow): the best reward that is an upgrade for it, unless it is already the main pick.
        local best, label
        for _, list in ipairs({choices, fixed}) do
            for _, d in ipairs(list) do
                local o = d.off
                if o and o.upgrade and not (choices[1] == d and d.upgrade) and (not best or o.value > best.value) then best = o end
                label = label or (o and o.label)
            end
        end
        if best then
            out[#out + 1] = OFF_COLOR .. 'Off-spec (' .. best.label .. '): ' .. best.info.name .. ' is an ' .. upgradeText(best)
                .. (best.current and ' Compared with your current gear.' or '') .. '|r'
        end
        if label then
            local specs = V.Specs(E.state)
            out[#out + 1] = '|cff969696Specs: ' .. (specs.active or '?') .. ' (active), ' .. label .. ' (your other spec).|r'
        end
        return #out > 0 and table.concat(out, '\n') or nil
    end

    local function atQuestGiver()
        local frame = _G.QuestFrame
        return type(frame) == 'table' and call(frame.IsShown, frame) == true
    end
    function V.RefreshRewards()
        queued = false
        local npc = atQuestGiver()
        local getLink = npc and GetQuestItemLink or GetQuestLogItemLink
        local choices, fixed, waiting = {}, {}, false
        for _, b in ipairs(rewardButtons(not npc)) do
            clearButton(b)
            local kind = b.type
            if call(b.IsShown, b) == true and (kind == 'choice' or kind == 'reward') and (b.objectType == nil or b.objectType == 'item') then
                local link = str(call(getLink, kind, call(b.GetID, b)))
                local id = link and tonumber(link:match('item:(%d+)'))
                local d = id and V.Compare(id, E.state)
                if d and d.waiting then
                    waiting = true
                elseif d and d.info then
                    local off = V.OffSpec(id, E.state)
                    d.off = off and not off.waiting and off.info and off or nil
                    b.gfCompare = d
                    if d.upgrade then
                        local mark = badge(b)
                        mark.arrow:Show()
                        mark.gain:SetText(d.percent and ('+' .. d.percent .. '%') or 'new')
                    end
                    local list = kind == 'choice' and choices or fixed
                    list[#list + 1] = d
                end
            end
        end
        if waiting and tries < RETRIES and C_Timer and C_Timer.After then
            tries = tries + 1
            queued = true
            C_Timer.After(RETRY_SECONDS, V.RefreshRewards)
        end
        local pages = ns.GFPages
        if not pages then return end
        if npc then
            if pages.RewardNote then call(pages.RewardNote, adviceText(choices, fixed)) end
        elseif pages.LogNote and call(pages.LogShown) == true then
            call(pages.LogNote, 'reward', adviceText(choices, fixed, true))
        end
    end
    local function schedule()
        if queued then return end
        queued, tries = true, 0
        if C_Timer and C_Timer.After then C_Timer.After(0.05, V.RefreshRewards) else V.RefreshRewards() end
    end
    function V.ClearRewards()
        for _, b in ipairs(rewardButtons()) do clearButton(b) end
        local pages = ns.GFPages
        if pages and pages.RewardNote then call(pages.RewardNote, nil) end
    end
    V.REWARD_EVENTS = {QUEST_DETAIL = schedule, QUEST_COMPLETE = schedule, QUEST_PROGRESS = V.ClearRewards,
        QUEST_FINISHED = V.ClearRewards}
    -- The quest log's shown quest changed: the same advice, for its log note (GF_PAGES in Main.lua).
    if type(hooksecurefunc) == 'function' then
        for _, name in ipairs({'QuestInfo_Display', 'QuestLog_SetSelection', 'QuestMapFrame_ShowQuestDetails'}) do
            if type(_G[name]) == 'function' then pcall(hooksecurefunc, name, schedule) end
        end
    end

    local function rewardTooltip(tip)
        if tip ~= _G.GameTooltip then return end
        local owner = call(tip.GetOwner, tip)
        local d = type(owner) == 'table' and owner.gfCompare
        if type(d) ~= 'table' then return end
        local head = (d.heading or 'Grinding Forever') .. ': '
        if d.upgrade then
            tip:AddLine(head .. (d.percent and ('upgrade +' .. d.percent .. '%') or (d.why or 'upgrade')), 0.25, 1, 0.35)
        else
            tip:AddLine(head .. (d.why or 'not an upgrade'), 0.6, 0.6, 0.6)
        end
        for _, line in ipairs(d.lines or {}) do
            if line.up then tip:AddLine('  ' .. line.text, 0.25, 1, 0.35) else tip:AddLine('  ' .. line.text, 1, 0.35, 0.3) end
        end
        local o = d.off
        if o and o.upgrade then
            tip:AddLine('Off-spec (' .. o.label .. '): ' .. (o.percent and ('upgrade +' .. o.percent .. '%') or (o.why or 'upgrade')), 0.43, 0.67, 1)
            local parts = {}
            for i, line in ipairs(o.lines or {}) do if i <= KEY_STATS then parts[i] = line.text end end
            if #parts > 0 then tip:AddLine('  ' .. table.concat(parts, ', '), 0.43, 0.67, 1) end
        end
    end
    local processor = _G.TooltipDataProcessor
    if processor and processor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
        pcall(processor.AddTooltipPostCall, Enum.TooltipDataType.Item, rewardTooltip)
    elseif _G.GameTooltip and _G.GameTooltip.HookScript then
        pcall(_G.GameTooltip.HookScript, _G.GameTooltip, 'OnTooltipSetItem', rewardTooltip)
    end
end

local events = type(CreateFrame) == 'function' and call(CreateFrame, 'Frame')
if events then
    for _, event in ipairs({'GET_ITEM_INFO_RECEIVED', 'ITEM_DATA_LOAD_RESULT', 'PLAYER_EQUIPMENT_CHANGED',
        'PLAYER_LEVEL_UP', 'CHARACTER_POINTS_CHANGED', 'PLAYER_TALENT_UPDATE', 'SKILL_LINES_CHANGED',
        'ACTIVE_TALENT_GROUP_CHANGED', 'PLAYER_SPECIALIZATION_CHANGED', 'TRAIT_CONFIG_UPDATED', 'PLAYER_ENTERING_WORLD'}) do
        pcall(events.RegisterEvent, events, event)
    end
    pcall(events.RegisterEvent, events, 'QUEST_LOG_UPDATE')
    for event in pairs(V.REWARD_EVENTS) do pcall(events.RegisterEvent, events, event) end
    -- Items arriving in a burst refresh the values once, half a second after the first.
    local refreshQueued = false
    local function refresh()
        refreshQueued = false
        reset(false)
        dirty()
    end
    events:SetScript('OnEvent', function(_, event, id)
        local rewardEvent = V.REWARD_EVENTS[event]
        if rewardEvent then
            rewardEvent()
        elseif event == 'GET_ITEM_INFO_RECEIVED' or event == 'ITEM_DATA_LOAD_RESULT' then
            if type(id) == 'number' and pending[id] then
                pending[id] = nil
                if not refreshQueued then
                    refreshQueued = true
                    if C_Timer and C_Timer.After then C_Timer.After(0.5, refresh) else refresh() end
                end
            end
        elseif event == 'QUEST_LOG_UPDATE' then
            cache = {} -- live rewards may have arrived; GF refreshes on quest events by itself
        elseif event == 'PLAYER_ENTERING_WORLD' then
            -- First visit with this spec active: what is worn now is its gear.
            local saved = E.db and type(E.db.specGear) == 'table' and E.db.specGear[Spec.active()]
            if not saved then pcall(Spec.snapshot) end
        else
            if event == 'PLAYER_EQUIPMENT_CHANGED' then pcall(Spec.snapshot) end
            reset(event == 'CHARACTER_POINTS_CHANGED' or event == 'PLAYER_TALENT_UPDATE' or event == 'PLAYER_LEVEL_UP'
                or event == 'ACTIVE_TALENT_GROUP_CHANGED' or event == 'PLAYER_SPECIALIZATION_CHANGED' or event == 'TRAIT_CONFIG_UPDATED')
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
-- "/gfp role [feral|agility|strength|caster|healer|tank|spelltank|auto]": show or set how gear is judged.
function V.Role(choice)
    if not ns.Print then return end
    if choice and choice ~= '' then
        if choice == 'auto' then
            if E.db then E.db.questValueRole = nil end
        elseif WEIGHTS[choice] then
            if not E.db then ns.Print('Grinding Forever has not finished loading.') return end
            E.db.questValueRole = choice
        else
            ns.Print('Use /gfp role feral, agility, strength, caster, healer, tank, spelltank or auto.') return
        end
        reset(true)
        dirty()
    end
    local ctx = context(E.state)
    ns.Print('Gear is judged as ' .. (ctx.spec or ctx.role) .. ', from ' .. tostring(ctx.roleSource) .. '.')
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
