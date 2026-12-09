-- Pre-BiS lists (BisListData.lua) in play: the tooltip line, and the check that a faction reward is still worth working toward.
-- Owner decisions 2026-12-07 (spec .scratch/bis-lists): ranks per spec slot, tabs are outfits; only the character's two specs;
-- shown on every item tooltip, as information beside GF's upgrade verdict (the arrow stays with the gear score).
-- Wanted: BiS or Great on a list of either spec, at most 10 levels below the item's required level, and the character owns
-- neither it nor an item ranked higher in that slot (rings, trinkets and dual-wield one-handers need two).
local _, ns = ...
local E = ns.Forever
local B = {}
ns.BisLists = B
if not E then return end
local call, public = E.Call, E.Public

local KINDS = {{key = 'pre', label = 'Pre-BiS'}, {key = 'raid', label = 'BiS'}}
local RANK_COLOURS = {{1, 0.5, 0}, {0.64, 0.21, 0.93}, {0, 0.44, 0.87}, {0.6, 0.6, 0.6}}
local TWO_SLOT = {finger = true, trinket = true}
local CLASS_NAMES = {WARRIOR = 'Warrior', PALADIN = 'Paladin', HUNTER = 'Hunter', ROGUE = 'Rogue', PRIEST = 'Priest',
    SHAMAN = 'Shaman', MAGE = 'Mage', WARLOCK = 'Warlock', DRUID = 'Druid'}
local LEVEL_WINDOW = 10

local function num(v) if public(v) and type(v) == 'number' then return v end end

-- Per kind and class: the lists, each with byItem[id] = best entry and bySlot[slot] = entries.
local index
local function build()
    local data = ns.BisListData
    index = {}
    if type(data) ~= 'table' then return end
    B.twin, B.same = data.twin or {}, data.same or {}
    for _, kind in ipairs(KINDS) do
        local block = data[kind.key]
        for _, list in ipairs(block and block.lists or {}) do
            local byItem, bySlot, both = {}, {}, {}
            for _, e in ipairs(list.items) do
                if not byItem[e.i] or e.r < byItem[e.i].r then byItem[e.i] = e end
                bySlot[e.s] = bySlot[e.s] or {}
                table.insert(bySlot[e.s], e)
                both[e.i] = (both[e.i] or 0) + ((e.s == 'mainhand' or e.s == 'offhand') and 1 or 0)
            end
            local entry = {kind = kind, list = list, byItem = byItem, bySlot = bySlot, dualWield = both}
            index[kind.key] = index[kind.key] or {}
            index[kind.key][list.class] = index[kind.key][list.class] or {}
            table.insert(index[kind.key][list.class], entry)
        end
    end
end
function B.Reset() index = nil end

local function canon(id) return B.same and B.same[id] or id end

-- The lists that belong to one of the character's specs. A Feral druid in bear form uses the Bear list, in cat form the
-- Cat list, and with no form known both; Survival has one list per set.
local function listsFor(kindKey, class, specs)
    if not index then build() end
    local out, seen = {}, {}
    for _, s in ipairs(specs or {}) do
        for _, entry in ipairs(index[kindKey] and index[kindKey][class] or {}) do
            local l = entry.list
            local role = l.role and l.role:lower()
            if l.spec == s.spec and not seen[entry] and (not role or not s.form or role == s.form) then
                seen[entry] = true
                out[#out + 1] = entry
            end
        end
    end
    return out
end

-- The entry for an item on a list: the item itself, an older id of the same piece, or its other-faction twin.
local function find(entry, id)
    id = canon(id)
    return entry.byItem[id] or (B.twin and B.twin[id] and entry.byItem[B.twin[id]])
end

local function title(entry)
    local l = entry.list
    local text = l.spec .. ' ' .. (CLASS_NAMES[l.class] or l.class)
    if l.role then text = text .. ' (' .. l.role:lower() .. ')' end
    if l.set then text = text .. ', ' .. l.set end
    return text
end

-- Tooltip lines for an item: {text, more, r, g, b}. `more` is the second line (outfits or note), may be nil.
function B.Lines(id, class, specs)
    local out = {}
    if type(id) ~= 'number' then return out end
    for _, kind in ipairs(KINDS) do
        for _, entry in ipairs(listsFor(kind.key, class, specs)) do
            local e = find(entry, id)
            if e then
                local parts = {}
                if e.n and e.n ~= 'in outfit' then parts[#parts + 1] = e.n end
                if e.o and #e.o > 0 and not entry.list.set then
                    local names = {}
                    for _, k in ipairs(e.o) do names[#names + 1] = entry.list.sets[k] end
                    parts[#parts + 1] = 'in ' .. table.concat(names, ', ')
                end
                local c = RANK_COLOURS[e.r] or RANK_COLOURS[4]
                out[#out + 1] = {text = kind.label .. ': ' .. (ns.BisListData.ranks[e.r] or '?') .. ', ' .. title(entry),
                    more = #parts > 0 and ('(' .. table.concat(parts, '; ') .. ')') or nil, r = c[1], g = c[2], b = c[3], rank = e.r}
            end
        end
    end
    return out
end

-- How many of these items the character owns (worn, bags, bank). `owned(id)` is the stand-in in tests.
local function ownedCount(ids, owned)
    local n = 0
    for id in pairs(ids) do n = n + (owned(id) or 0) end
    return n
end

-- Is this item still wanted because of the lists? -> true, reason text; or false.
-- s (all optional, stand-ins for tests): class, specs, level, reqLevel(id), owned(id) -> count.
function B.Wanted(id, s)
    s = s or {}
    if type(id) ~= 'number' then return false end
    local class, specs = s.class, s.specs
    if not class and ns.QuestValue and ns.QuestValue.MySpecs then class, specs = ns.QuestValue.MySpecs() end
    if not class then return false end
    local level = s.level or num(call(UnitLevel, 'player')) or 1
    local req = s.reqLevel and s.reqLevel(id) or B.RequiredLevel(id)
    if req and level < req - LEVEL_WINDOW then return false end
    local owned = s.owned or B.Owned
    for _, kind in ipairs(KINDS) do
        for _, entry in ipairs(listsFor(kind.key, class, specs)) do
            local e = find(entry, id)
            if e and e.r <= 2 then
                -- This item (any of its ids) and everything ranked higher in its slot of this list.
                local ids = {[canon(id)] = true, [e.i] = true}
                if B.twin[e.i] then ids[B.twin[e.i]] = true end
                for old, new in pairs(B.same) do if ids[new] then ids[old] = true end end
                for _, other in ipairs(entry.bySlot[e.s] or {}) do
                    if other.r < e.r then
                        ids[other.i] = true
                        if B.twin[other.i] then ids[B.twin[other.i]] = true end
                    end
                end
                local need = (TWO_SLOT[e.s] or (entry.dualWield[e.i] or 0) >= 2) and 2 or 1
                if ownedCount(ids, owned) < need then
                    return true, kind.label .. ' ' .. ns.BisListData.ranks[e.r] .. ' for ' .. title(entry)
                end
            end
        end
    end
    return false
end

-- Live: required level from the game, and owned count from bags + bank (GetItemCount) and worn slots.
function B.RequiredLevel(id)
    local f = C_Item and C_Item.GetItemInfo or GetItemInfo
    local _, _, _, _, minLevel = call(f, id)
    return num(minLevel)
end
function B.Owned(id)
    local f = C_Item and C_Item.GetItemCount or GetItemCount
    local n = num(call(f, id, true)) or 0
    if n == 0 then
        for slot = 1, 19 do
            if num(call(GetInventoryItemID, 'player', slot)) == id then n = n + 1 end
        end
    end
    return n
end

-- The tooltip: every item tooltip (vendor, bags, bank, links, quest rewards).
local function itemId(tip)
    local _, link = call(tip.GetItem, tip)
    if type(link) ~= 'string' or not public(link) then return nil end
    return tonumber(link:match('item:(%d+)'))
end
function B.AddToTooltip(tip)
    if type(tip) ~= 'table' or type(tip.AddLine) ~= 'function' then return end
    local id = itemId(tip)
    if not id or not (ns.QuestValue and ns.QuestValue.MySpecs) then return end
    local ok, class, specs = pcall(ns.QuestValue.MySpecs)
    if not ok or not class then return end
    for _, line in ipairs(B.Lines(id, class, specs)) do
        tip:AddLine(line.text, line.r, line.g, line.b)
        if line.more then tip:AddLine('   ' .. line.more, line.r, line.g, line.b) end
    end
end

local processor = _G.TooltipDataProcessor
if processor and processor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
    pcall(processor.AddTooltipPostCall, Enum.TooltipDataType.Item, B.AddToTooltip)
else
    for _, name in ipairs({'GameTooltip', 'ItemRefTooltip'}) do
        local tip = _G[name]
        if tip and tip.HookScript then pcall(tip.HookScript, tip, 'OnTooltipSetItem', B.AddToTooltip) end
    end
end
