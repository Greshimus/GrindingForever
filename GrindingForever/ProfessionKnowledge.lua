local addonName, ns = ...
local P = {}
ns.ProfessionKnowledge = P

P.maps = {
    Westfall = 1436, ["Redridge Mountains"] = 1433, ["Deadwind Pass"] = 1430,
    ["Swamp of Sorrows"] = 1435, Azshara = 1447, Silithus = 1451,
}

-- Camp destinations are open routes with no inferred segments.
local function camp(zone, level, x, y, targets, ...)
    return {kind="Cloth", zone=zone, minSkill=1, minLevel=level,
        materials={...}, points={{x,y}}, mode="open", targets=targets}
end
P.maps["Western Plaguelands"] = 1422
local function hordeCamp(...)
    local route = camp(...)
    route.faction = "Horde"
    return route
end
P.camps = {
    hordeCamp("Durotar", 6, 59.2, 58.5, "Kul Tiras sailors and marines at Tiragarde Keep", "Linen Cloth"),
    hordeCamp("The Barrens", 16, 44, 51, "Bristleback quilboars", "Wool Cloth", "Linen Cloth"),
    hordeCamp("Hillsbrad Foothills", 22, 33, 41, "Hillsbrad farmers and footmen", "Wool Cloth", "Linen Cloth"),
    camp("Westfall", 11, 47, 19, "Riverpaw gnolls and Defias", "Linen Cloth"),
    camp("The Barrens", 12, 63, 46, "Southsea pirates", "Linen Cloth"),
    camp("Hillsbrad Foothills", 20, 79, 43, "Durnholde Syndicate", "Wool Cloth", "Linen Cloth"),
    camp("Arathi Highlands", 30, 32, 29, "Northfold Manor Syndicate", "Silk Cloth"),
    camp("Stranglethorn Vale", 34, 24, 11, "Bloodscalp trolls", "Silk Cloth"),
    camp("Tanaris", 45, 40, 54, "Dunemaul ogres", "Mageweave Cloth"),
    camp("Felwood", 49, 41.1, 82.9, "Jadefire Glen satyrs", "Mageweave Cloth"),
    camp("Felwood", 52, 42, 18, "Jadefire Run satyrs", "Felcloth", "Runecloth"),
    camp("Western Plaguelands", 56, 63, 58, "Gahrron's Withering ghosts", "Runecloth"),
    camp("Winterspring", 56, 67, 37.4, "Winterfall furbolgs", "Runecloth"),
    camp("Silithus", 58, 39, 45, "Twilight's Hammer cultists", "Runecloth"),
}

-- Camp approaches only. Skinning tables can overlap between leather tiers.
local function skin(zone, level, skill, x, y, targets, ...)
    P.camps[#P.camps+1] = {kind="Skinning",zone=zone,minLevel=level,minSkill=skill,
        points={{x,y}},mode="open",targets=targets,materials={...}}
end
P.maps["Ashenvale"] = 1440
P.maps["Dustwallow Marsh"] = 1445
skin("Darkshore", 14, 75, 48, 34, "Moonstalkers", "Light Leather")
skin("Wetlands", 22, 115, 33, 49, "Mottled Raptors", "Light Leather", "Medium Leather")
skin("Wetlands", 26, 135, 33.9, 48.3, "Mottled Razormaws", "Heavy Leather")
skin("Duskwood", 27, 145, 72, 74, "Nightbane worgen", "Medium Leather", "Heavy Leather")
skin("Tanaris", 47, 240, 34.3, 66.1, "Rabid Blisterpaws", "Thick Leather")
skin("Winterspring", 55, 285, 66, 42, "Ice Thistle Yetis outside the cave", "Rugged Leather")

function P.InitializeFulfillmentTooltips(E)
    local crates = {
        [248682] = {{2447,20}, {765,20}, {2449,10}, {785,10}, {2450,10}},
        [248683] = {{2770,20}, {2771,20}},
        [248685] = {{10940,20}, {10939,4}, {10978,6}, {11084,2}},
        [248702] = {{4231,2}, {2996,20}},
        [248703] = {{2840,20}, {3576,20}, {2841,10}},
        [248704] = {{4359,16}, {4361,16}, {4363,4}},
        [248684] = {{2589,40}, {2318,20}},
        [248688] = {{2592,20}, {4306,40}, {2319,20}},
    }
    local names = {[2589]="Linen Cloth",[2318]="Light Leather",[2592]="Wool Cloth",
        [4306]="Silk Cloth",[2319]="Medium Leather"}
    local writs = {}
    for _, quest in pairs(ns.ForeverQuestData and ns.ForeverQuestData.quests or {}) do
        if type(quest.title) == "string" and quest.title:match("^Craftsman's Writ: ") then
            for _, start in ipairs(quest.starts or {}) do
                if start.kind == "item" then
                    local items = {}
                    for _, objective in ipairs(quest.objectives or {}) do
                        if objective.kind == "item" and objective.target ~= start.id
                            and type(objective.target) == "number" and type(objective.count) == "number"
                            and objective.count > 0 then
                            items[objective.target] = objective.count
                        end
                    end
                    if next(items) then writs[start.id] = items end
                end
            end
        end
    end
    local function owned(itemID)
        local count = E.Call(C_Item and C_Item.GetItemCount or GetItemCount, itemID)
        if E.Public(count) and type(count) == "number" then return count end
    end
    local function itemName(itemID)
        local name = names[itemID] or E.Call(GetItemInfo, itemID)
        if E.Public(name) and type(name) == "string" then return name end
        return "item " .. itemID
    end
    local function craftFromBags(product, missing)
        local known
        for _, recipe in pairs(E.recipes or {}) do
            local plan = recipe.fulfillment
            if recipe.productID == product and plan and E.Known(recipe) then
                known = true
                local batches = math.ceil(missing / plan.yield)
                local covered = true
                for material, amount in pairs(plan.reagents) do
                    if (owned(material) or 0) < amount * batches then
                        covered = false
                        break
                    end
                end
                if covered then return true, known end
            end
        end
        return false, known
    end
    local function addFulfillment(tooltip, itemID)
        local function line(value)
            tooltip:AddLine(value, .8, .9, 1, true)
        end
        local options = crates[itemID]
        if options then
            local counts = {}
            for _, option in ipairs(options) do
                local id, quantity = unpack(option)
                local count, name = owned(id), itemName(id)
                if count and count >= quantity then
                    line("GF fill from bags: " .. quantity .. " " .. name)
                    return
                end
                counts[#counts+1] = (count or "?") .. "/" .. quantity .. " " .. name
            end
            line("GF crate supplies: " .. table.concat(counts, ", "))
            return
        end
        if not writs[itemID] then return end
        for product, quantity in pairs(writs[itemID]) do
            local count, name = owned(product), itemName(product)
            if not count then
                line("GF: Bag count unavailable for " .. name .. ".")
            elseif count >= quantity then
                line("GF: Bags cover " .. quantity .. " " .. name .. ".")
            else
                local missing = quantity - count
                local covered, known = craftFromBags(product, missing)
                if covered then
                    line("GF craft from bags: " .. missing .. " " .. name)
                else
                    line("GF: Missing " .. missing .. " " .. name .. ".")
                    if known then line("GF: Check reagents for your learned recipe.")
                    else line("GF: Open the profession window to check your recipe.") end
                end
            end
        end
    end
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum
        and Enum.TooltipDataType and Enum.TooltipDataType.Item then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
            if tooltip == GameTooltip and data and E.Public(data.id) then addFulfillment(tooltip, data.id) end
        end)
    elseif GameTooltip and GameTooltip.HookScript then
        pcall(GameTooltip.HookScript, GameTooltip, "OnTooltipSetItem", function(tooltip)
            local _, link = tooltip:GetItem()
            if E.Public(link) and type(link) == "string" then
                addFulfillment(tooltip, tonumber(link:match("item:(%d+)")))
            end
        end)
    end
end
