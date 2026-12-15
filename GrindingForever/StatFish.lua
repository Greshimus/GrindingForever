-- The "Stat fish" card (farm routes ticket 23): on the Farming tab's picker page, with no fish picked, under the Fishing
-- skill-up card, up to 3 fish whose cooked food gives the most for the player's spec. Characters with both Fishing and
-- Cooking only.
-- - What a food gives is read from its tooltip in game (Forever rebalanced the fish foods; GF ships no buff data): the
--   stats after "well fed". A food whose tooltip names no stat (only the kill XP) is never a Stat fish.
-- - Worth = the spec's stat weight (PlanData.statWeights, the weights gear uses) x the buff's number. The spec comes
--   from talents (the tree with the most points, as for gear); "/gfp role" is not used here (owner, ticket 23 Q9).
--   Crit that names no kind counts for every spec at its crit weight (owner, 2026-12-14); spell crit at its spell crit
--   weight; melee crit only for specs with an attack power weight, ranged crit only with a ranged attack power weight.
-- - A row needs a recipe the player knows, or can learn now from a trainer, vendor or quest at their Cooking skill
--   (drop-only recipes once known), a food edible at their level, and a fish that bites somewhere at their Fishing.
-- - Rows: highest worth first, then the nearer water. The bottom line names the next better food the player can't make
--   yet and what is missing; then the spec used.
-- Reads FishingSpots.lua, ProfessionPathFacts (Cooking products), RecipeSourceFacts (reagents, recipe sources) and
-- QuestValue (spec weights); never changes the plan.
local _, ns = ...
local floor, min, concat, sort = math.floor, math.min, table.concat, table.sort
local pairs, ipairs, type, tostring, tonumber, pcall = pairs, ipairs, type, tostring, tonumber, pcall

local SF = { epoch = 0 }
ns.StatFish = SF
local ROWS = 3
local COOKING = 3   -- Cooking's place in RecipeSourceFacts.professions
-- "fish -> food": GF's own arrow, the Farming headers' triangle with their gold tint (.96, .83, .54), drawn in the text;
-- the game font has no arrow glyph.
local ARROW = " |TInterface\\AddOns\\GrindingForever\\Media\\ControlTriangleRight:0:0:0:0:64:64:0:64:0:64:245:212:138|t "

local function read(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b, c = pcall(fn, ...)
    if ok then return a, b, c end
end

-- ---------------------------------------------------------------- what a food's tooltip says it gives

-- Words of a stat in a "well fed" buff, the stat's code (as gear weights name it) and how the card says it. Longer
-- words first: a match is blanked out before the next word is looked for.
local STATS = {
    { "ranged attack power", "RAP", "ranged attack power" },
    { "attack power", "AP", "attack power" },
    { "spell damage", "SPELLDMG", "spell damage" },
    { "healing", "HEAL", "healing" },
    { "mana every 5", "MP5", "mana per 5 sec" },
    { "mana per 5", "MP5", "mana per 5 sec" },
    { "spirit", "SPI", "Spirit" },
    { "stamina", "STA", "Stamina" },
    { "agility", "AGI", "Agility" },
    { "strength", "STR", "Strength" },
    { "intellect", "INT", "Intellect" },
    { "fishing", "FISHING", "Fishing" },
}
local function plainFind(text, word) return text:find(word, 1, true) end
local LABEL = { CRIT = "crit", SPELLCRIT = "spell crit", MELEECRIT = "melee crit", RANGEDCRIT = "ranged crit" }
for _, s in ipairs(STATS) do LABEL[s[2]] = s[3] end
-- Crit's kind comes from any word of the piece ("spell critical", "critical strike chance with melee attacks",
-- "chance to critically hit with spells"); crit that names no kind is plain crit.
local function critIn(part)
    if not plainFind(part, "crit") then return nil end
    if plainFind(part, "spell") then return "SPELLCRIT" end
    if plainFind(part, "melee") then return "MELEECRIT" end
    if plainFind(part, "ranged") then return "RANGEDCRIT" end
    return "CRIT"
end

local function blank(text, word)
    local at = plainFind(text, word)
    if not at then return text end
    return text:sub(1, at - 1) .. (" "):rep(#word) .. text:sub(at + #word)
end

-- The stat codes one piece of the buff names; "damage" counts as spell damage when the buff is about spells.
local function statsIn(part, clause)
    local codes, text = { critIn(part) }, part
    for _, s in ipairs(STATS) do
        while plainFind(text, s[1]) do
            codes[#codes + 1] = s[2]
            text = blank(text, s[1])
        end
    end
    -- "critical damage" is no spell damage.
    if not plainFind(part, "crit") and plainFind(text, "damage") and (plainFind(clause, "spell") or plainFind(clause, "magic")) then
        codes[#codes + 1] = "SPELLDMG"
    end
    return codes
end

-- A food's buff from its tooltip lines: {{code =, amount =, percent =}, ...}, or nil when it names no stat. Reads the words
-- after "well fed" up to "for N min", piece by piece ("and", commas); a piece without a number takes the next one (or
-- the last). Kill XP is not a stat.
function SF.ParseBuff(lines)
    for _, line in ipairs(type(lines) == "table" and lines or {}) do
        local low = type(line) == "string" and line:lower() or ""
        local at = plainFind(low, "well fed")
        if at then
            local clause = low:sub(at + 8):gsub("for %d+ min.*$", "")
            local buff, waiting, last, lastPercent = {}, {}, nil, false
            for part in (clause:gsub(" and ", ","):gsub(";", ",") .. ","):gmatch("([^,]*),") do
                if not (plainFind(part, "experience") or part:find("%f[%a]xp%f[%A]")) then
                    local number, sign = part:match("(%d+%.?%d*)%s*(%%?)")
                    number = tonumber(number)
                    for _, code in ipairs(statsIn(part, clause)) do waiting[#waiting + 1] = code end
                    if number then
                        last, lastPercent = number, sign == "%"
                        for _, code in ipairs(waiting) do buff[#buff + 1] = { code = code, amount = number, percent = lastPercent } end
                        waiting = {}
                    end
                end
            end
            for _, code in ipairs(waiting) do
                if last then buff[#buff + 1] = { code = code, amount = last, percent = lastPercent } end
            end
            if #buff > 0 then return buff end
        end
    end
    return nil
end

-- "+40 attack power", "+1% crit", "+40 attack power, +40 ranged attack power".
function SF.BuffText(buff)
    local out = {}
    for _, b in ipairs(buff or {}) do
        local n = b.amount % 1 == 0 and tostring(floor(b.amount)) or tostring(b.amount)
        out[#out + 1] = "+" .. n .. (b.percent and "%" or "") .. " " .. (LABEL[b.code] or b.code)
    end
    return concat(out, ", ")
end

-- What a buff is worth to a spec: weight x number per stat. Crit at the crit weight, but melee crit only for specs with
-- an attack power weight and ranged crit only with a ranged attack power weight; spell damage falls back on the spell power weight; Fishing is worth nothing.
local WEIGHT_OF = {
    SPELLDMG = function(w) return w.SPELLDMG or w.SP end,
    MELEECRIT = function(w) return (w.AP or 0) > 0 and w.CRIT or 0 end,
    RANGEDCRIT = function(w) return (w.RAP or 0) > 0 and w.CRIT or 0 end,
    FISHING = function() return 0 end,
}
function SF.Worth(buff, weights)
    weights = type(weights) == "table" and weights or {}
    local worth = 0
    for _, b in ipairs(buff or {}) do
        local rule = WEIGHT_OF[b.code]
        local w
        if rule then w = rule(weights) else w = weights[b.code] end
        worth = worth + b.amount * (type(w) == "number" and w or 0)
    end
    return worth
end

-- Without C_TooltipInfo: a hidden tooltip of GF's own, read line by line.
local scanner
local function scanTooltip(item)
    if not scanner and type(CreateFrame) == "function" then
        scanner = read(CreateFrame, "GameTooltip", "GrindingForeverStatFishScan", nil, "GameTooltipTemplate") or false
    end
    local lines = {}
    if not (scanner and ns.SetNativeItemTooltip) then return lines end
    read(scanner.SetOwner, scanner, WorldFrame or UIParent, "ANCHOR_NONE")
    if not ns.SetNativeItemTooltip(scanner, item) then return lines end
    for i = 1, read(scanner.NumLines, scanner) or 0 do
        local left = _G["GrindingForeverStatFishScanTextLeft" .. i]
        local text = left and read(left.GetText, left)
        if type(text) == "string" then lines[#lines + 1] = text end
    end
    read(scanner.Hide, scanner)
    return lines
end

-- The game's tooltip lines for an item, or nil while it is still loading (asked for; the card redraws when it comes).
local pending = {}
function SF.TooltipLines(item)
    local name = read(C_Item and C_Item.GetItemInfo or GetItemInfo, item)
    local get = C_TooltipInfo and C_TooltipInfo.GetItemByID
    local lines = {}
    if name and get then
        local data = read(get, item)
        for _, line in ipairs(type(data) == "table" and type(data.lines) == "table" and data.lines or {}) do
            if type(line) == "table" and type(line.leftText) == "string" then lines[#lines + 1] = line.leftText end
        end
    elseif name then
        lines = scanTooltip(item)
    end
    if #lines == 0 or plainFind(lines[1], "Retrieving") then
        pending[item] = true
        local request = C_Item and C_Item.RequestLoadItemDataByID
        if request then read(request, item) end
        return nil
    end
    return lines
end

-- Redraw once when items asked for arrive (they come in bursts).
local watcher = type(CreateFrame) == "function" and CreateFrame("Frame")
if watcher then
    local due = false
    local function changed()
        due = false
        SF.epoch = SF.epoch + 1
        if type(SF.OnChange) == "function" then pcall(SF.OnChange) end
    end
    pcall(watcher.RegisterEvent, watcher, "GET_ITEM_INFO_RECEIVED")
    pcall(watcher.SetScript, watcher, "OnEvent", function(_, _, id)
        if not pending[id] then return end
        pending[id] = nil
        if due then return end
        due = true
        if C_Timer and C_Timer.After then C_Timer.After(0.5, changed) else changed() end
    end)
end

-- ---------------------------------------------------------------- recipes that cook a fish

-- Every Cooking recipe of a fish some water gives: {spell, food, level, learn, how, fish, name, sources}. Worked out once.
local recipes
local function recipeList()
    if recipes then return recipes end
    local FS, PPF, RSF = ns.FishingSpots, ns.ProfessionPathFacts, ns.RecipeSourceFacts
    local pace = PPF and PPF.Pace and PPF.Pace.Cooking and PPF.Pace.Cooking.products
    local ingredients = RSF and RSF.ingredients
    if not (FS and pace and ingredients) then return {} end
    local rows = {}
    for _, row in ipairs(RSF.recipes or {}) do
        if row[1] == COOKING and type(row[2]) == "number" then rows[row[2]] = row end
    end
    recipes = {}
    for _, p in ipairs(pace) do
        local fish
        for _, reagent in ipairs(ingredients[p[1]] or {}) do
            if FS.Gives(reagent[1]) then fish = reagent[1]; break end
        end
        if fish then
            local row = rows[p[1]]
            recipes[#recipes + 1] = { spell = p[1], food = p[2], level = p[3] or 0, learn = p[4] or 1, how = p[5],
                fish = fish, name = row and row[3], sources = row and row[7] or {} }
        end
    end
    return recipes
end

-- Where a recipe is learned for the player's faction ("Gikkix, Tanaris"): the nearest vendor, trainer or quest that
-- serves them (on their continent first), or nil when none does (drops name no place).
local function learnWhere(recipe, s)
    local RSF, PPF, FS = ns.RecipeSourceFacts, ns.ProfessionPathFacts, ns.FishingSpots
    local entities = RSF and RSF.entities or {}
    local world = s.world or (FS and FS.DefaultWorld())
    local p = s.position
    local here = type(p) == "table" and p.status == "available" and type(p.mapID) == "number"
        and { read(world, p.mapID, (p.x or 0) * 100, (p.y or 0) * 100) } or {}
    local best, bestFar
    local function offer(text, side, map, x, y)
        if not (side == nil or side == "Neutral" or side == s.faction) then return end
        local far = 1e9
        local c, wx, wy = read(world, map, x, y)
        if c ~= nil and c == here[1] and type(wx) == "number" and type(here[2]) == "number" then
            far = ((wx - here[2]) ^ 2 + (wy - here[3]) ^ 2) ^ 0.5
        end
        if not best or far < bestFar then best, bestFar = text, far end
    end
    for _, source in ipairs(recipe.sources) do
        local kind, id = source[1], source[2]
        -- entities rows are {name, zone, uiMapID, x, y, faction}; ProfessionPathFacts.Vendors {name, zone, x, y, faction}.
        local e = (kind == "Vendor" or kind == "Trainer" or kind == "Quest") and entities[kind] and entities[kind][id]
        if e then
            local text = kind == "Quest" and ("learn from a quest in " .. tostring(e[2]))
                or ("learn from " .. tostring(e[1]) .. ", " .. tostring(e[2]))
            offer(text, e[6], e[3], e[4], e[5])
        elseif kind == "Vendor" then
            local old = PPF and PPF.Vendors and PPF.Vendors[id]
            if old then offer("learn from " .. old[1] .. ", " .. old[2], old[5]) end
        elseif kind == "Trainer" then
            offer("learn from a Cooking trainer")
        end
    end
    if not best and recipe.how == "trainer" then best = "learn from a Cooking trainer" end
    return best
end

-- ---------------------------------------------------------------- the player

-- The player's Cooking rank, or nil without Cooking.
function SF.CookingSkill()
    for i = 1, read(GetNumSkillLines) or 0 do
        local ok, name, header, _, rank = pcall(GetSkillLineInfo, i)
        if ok and not header and name == "Cooking" and type(rank) == "number" then return rank end
    end
    local E = ns.Forever
    local skill = E and E.state and E.state.skills and E.state.skills.Cooking
    return skill and type(skill.rank) == "number" and skill.rank or nil
end

-- Cooking recipes the player knows: the Cooking window's saved book, or the game's spell check.
local function knownRecipes()
    local runtime = ns.QuestGathering and ns.QuestGathering.Runtime
    local book = runtime and runtime.books and runtime.books.Cooking
    local E = ns.Forever
    book = book or (E and E.db and E.db.craftingBooks and E.db.craftingBooks.Cooking)
    local set = {}
    for _, row in ipairs(type(book) == "table" and type(book.rows) == "table" and book.rows or {}) do
        if type(row) == "table" and row.id and row.known ~= false then set[row.id] = true end
    end
    return function(spell) return set[spell] == true or read(IsPlayerSpell, spell) == true end
end

-- Fills what the caller left out from the game.
local function gameState(s)
    s = s or {}
    local FS = ns.FishingSpots
    if s.fishing == nil and FS then s.fishing = FS.FishingSkill() end
    if s.cooking == nil then s.cooking = SF.CookingSkill() end
    if s.level == nil then s.level = read(UnitLevel, "player") or 1 end
    if s.faction == nil then s.faction = read(UnitFactionGroup, "player") end
    if s.known == nil then s.known = knownRecipes() end
    if s.weights == nil then
        local V = ns.QuestValue
        if V and V.TalentWeights then s.weights, s.label, s.talented = V.TalentWeights() end
    end
    if s.position == nil then
        local client = ns.Retail and ns.Retail.Client
        s.position = client and read(client.PlayerPosition)
    end
    if s.tooltip == nil then s.tooltip, s.cacheBuffs = SF.TooltipLines, true end
    return s
end

-- The lowest Fishing at which a fish bites anywhere, and that water's zone; the data never changes, so kept per fish.
local easiest = {}
local function easiestBite(fish)
    if easiest[fish] == nil then
        local skill, zone = ns.FishingSpots.EasiestBite(fish)
        easiest[fish] = skill and { skill, zone } or false
    end
    local e = easiest[fish]
    if e then return e[1], e[2] end
end

-- A food's buff, read once per food from the game's tooltip (tooltips never change); nil while loading or no stat.
local buffs = {}
local function buffOf(food, s)
    if s.cacheBuffs and buffs[food] ~= nil then return buffs[food] or nil end
    local lines = s.tooltip(food)
    if not lines then return nil end
    local buff = SF.ParseBuff(lines)
    -- "No stat" is kept only once the Use line has loaded (its spell text can come later than the item).
    local used = false
    for _, line in ipairs(lines) do used = used or (type(line) == "string" and line:find("^Use:") ~= nil) end
    if s.cacheBuffs and (buff or used) then buffs[food] = buff or false end
    return buff
end

-- ---------------------------------------------------------------- the card

local function waterText(water)
    local place = water.place == water.zone and water.zone or (water.place .. ", " .. water.zone)
    if water.elsewhere then return place .. ", other continent" end
    return place .. ", " .. floor(water.yards + 0.5) .. " yd"
end

local function foodName(recipe)
    local name = read(C_Item and C_Item.GetItemInfo or GetItemInfo, recipe.food)
    return type(name) == "string" and name ~= "" and name or recipe.name or ("Item " .. recipe.food)
end

-- Row order: highest worth, then the nearer water (the other continent, then no place on the map, last), then the name.
local function far(e) return e.water == nil and 2 or e.water.elsewhere and 1 or 0 end
local function ahead(a, b)
    if a.worth ~= b.worth then return a.worth > b.worth end
    if far(a) ~= far(b) then return far(a) < far(b) end
    if a.water and b.water and not a.water.elsewhere and a.water.yards ~= b.water.yards then
        return a.water.yards < b.water.yards
    end
    return foodName(a.recipe) < foodName(b.recipe)
end

-- Which of two foods the player can't make yet is reached sooner: lower Cooking, then level, then Fishing; then the
-- higher worth, then the name.
local function sooner(a, b)
    if a.cooking ~= b.cooking then return a.cooking < b.cooking end
    if a.recipe.level ~= b.recipe.level then return a.recipe.level < b.recipe.level end
    if a.fishingNeed ~= b.fishingNeed then return a.fishingNeed < b.fishingNeed end
    if a.worth ~= b.worth then return a.worth > b.worth end
    return foodName(a.recipe) < foodName(b.recipe)
end

-- The card for the player (or for `s`: fishing, cooking, level, faction, known(spell), weights, label, talented,
-- position, world, tooltip(item) -> lines; what is left out comes from the game): {title, rows = {{text, fish, food,
-- }}, lines}. Nil without Fishing or Cooking.
function SF.Card(s)
    s = gameState(s)
    local FS = ns.FishingSpots
    if not FS or type(s.fishing) ~= "number" or type(s.cooking) ~= "number" then return nil end
    local rows, later, loading = {}, {}, false
    for _, recipe in ipairs(recipeList()) do
        local buff = buffOf(recipe.food, s)
        if not buff and pending[recipe.food] then loading = true end
        local worth = buff and SF.Worth(buff, s.weights) or 0
        if worth > 0 then
            local known = recipe.how == "default" or s.known(recipe.spell)
            local where = not known and learnWhere(recipe, s) or nil
            local obtainable = known or where ~= nil   -- a drop names no place, so drop-only recipes count once known
            if obtainable then
                local easiest, easiestZone = easiestBite(recipe.fish)
                local missing = {}
                if not known and recipe.learn > s.cooking then missing[#missing + 1] = "Cooking " .. recipe.learn end
                if recipe.level > s.level then missing[#missing + 1] = "level " .. recipe.level end
                local fishMissing = easiest and easiest > s.fishing
                -- Owner 2026-12-14: "Fishing 330 with a lure (Azshara)": the skill counts pole, lure and gear.
                if fishMissing then
                    local there = FS.NearestBite(recipe.fish, easiest, s.position, s.world)
                    missing[#missing + 1] = "Fishing " .. easiest .. " with a lure ("
                        .. tostring(there and there.zone or easiestZone) .. ")"
                end
                local entry = { recipe = recipe, buff = buff, worth = worth, known = known, where = where,
                    missing = missing, fishMissing = fishMissing,
                    cooking = not known and recipe.learn > s.cooking and recipe.learn or 0,
                    fishingNeed = fishMissing and easiest or 0 }
                if #missing == 0 and easiest then
                    entry.water = FS.NearestBite(recipe.fish, s.fishing, s.position, s.world)
                    rows[#rows + 1] = entry
                elseif #missing > 0 then
                    later[#later + 1] = entry
                end
            end
        end
    end
    sort(rows, ahead)
    local card = { title = "Stat fish", rows = {}, lines = {} }
    for i = 1, min(ROWS, #rows) do
        local e = rows[i]
        local fish = FS.NameOf(e.recipe.fish)
        local text = fish .. (e.water and e.water.seasonal and " (seasonal)" or "") .. ARROW .. foodName(e.recipe)
            .. ", " .. SF.BuffText(e.buff) .. " · "
            .. (e.water and waterText(e.water) or ("bites from Fishing " .. tostring(easiestBite(e.recipe.fish))))
        if not e.known and e.where then text = text .. "; " .. e.where end
        card.rows[i] = { text = text, fish = e.recipe.fish }
    end
    if #rows == 0 then
        card.lines[#card.lines + 1] = loading and "Reading food tooltips..."
            or ("No stat food for your spec at Cooking " .. s.cooking .. " yet")
    end
    -- The next better food: the soonest reached of those worth more than the best row (any, with no rows); when none is,
    -- the soonest worth as much (the same buff a tier up, e.g. Mightfish Steak after Poached Sunscale Salmon).
    local top, best, same = rows[1] and rows[1].worth or 0, nil, nil
    for _, e in ipairs(later) do
        if e.worth > top and (not best or sooner(e, best)) then best = e end
        if e.worth == top and (not same or sooner(e, same)) then same = e end
    end
    best = best or same
    if best then
        card.lines[#card.lines + 1] = concat(best.missing, ", ") .. ": "
            .. (best.fishMissing and (FS.NameOf(best.recipe.fish) .. ARROW) or "") .. foodName(best.recipe) .. ", "
            .. SF.BuffText(best.buff)
    end
    card.lines[#card.lines + 1] = "for " .. (s.label or "leveling")
        .. (s.talented and " (from talents)" or " (no talent points yet)")
    return card
end
