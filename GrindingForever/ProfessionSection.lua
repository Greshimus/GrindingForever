-- The Professions section on "The plan" page (crafting plan ticket 12; owner approved the picture 2026-12-08:
-- E:\GF\notes\gf-professions-section-preview.png). One block per profession the character has: name and skill, the
-- status on the right ("N behind" at 15 or more under pace, "on pace", "ahead" above it), "Pace for level N: X", what's
-- next in the step list's own words with one short line under it, Start / Skip when something can start now, an
-- optional "Then:" line, and the "no route" note from ticket 07. Gathering professions get a block without buttons.
-- Start selects the step in the step list (it is already there); Skip selects it and presses the step list's Skip, so
-- both act exactly like the step list's controls. A specialization choice is picked here as in the step list.
-- PS.Blocks is pure (replays feed it); PS.Live gathers the character's state; PS.Act runs a button.
local _, ns = ...
local PS = {}
ns.ProfessionSection = PS

local format, concat = string.format, table.concat
local pairs, ipairs, type, tonumber = pairs, ipairs, type, tonumber
local NONE = {}
local DOT = '\194\183'
local BEHIND = 15
PS.BEHIND = BEHIND

local CRAFTS = {'Alchemy', 'Blacksmithing', 'Enchanting', 'Engineering', 'Leatherworking', 'Tailoring'}
local GATHERING = {'Herbalism', 'Mining', 'Skinning'}
local SECONDARY = {'Cooking', 'First Aid', 'Fishing'}
local ORDER = {}
for _, list in ipairs({CRAFTS, GATHERING, SECONDARY}) do for _, p in ipairs(list) do ORDER[#ORDER + 1] = p end end
local GATHER_LINE = {Herbalism = 'Picks herbs along the ring', Mining = 'Mines ore along the ring',
    Skinning = 'Skins beasts along the ring', Fishing = 'Fishes along the way'}
local RANK = {[150] = 'Journeyman', [225] = 'Expert', [300] = 'Artisan'}
local NEXT_CAP = {[75] = 150, [150] = 225, [225] = 300}
-- The level a crafting rank needs (ticket 03); the skill the trainer asks for (Journeyman 50, Expert 125, Artisan 200).
local RANK_LEVEL = {[150] = 10, [225] = 20, [300] = 35}
local function rankSkill(newCap) return newCap - 100 end
local CAPITALS = {[1453] = true, [1454] = true, [1455] = true, [1456] = true, [1457] = true, [1458] = true}

local function list(names, n)
    n = n or 3
    local out = {}
    for i = 1, math.min(#names, n) do out[i] = names[i] end
    local text
    if #out <= 1 then text = out[1] or ''
    else text = concat(out, ', ', 1, #out - 1) .. ' and ' .. out[#out] end
    if #names > n then text = concat(out, ', ') .. format(' and %d more', #names - n) end
    return text
end
-- "Orgrimmar:1454" -> "Orgrimmar", true (a capital).
local function townOf(key)
    if type(key) ~= 'string' then return nil end
    local name, map = key:match('^(.-):(%d+)$')
    return name or key, CAPITALS[tonumber(map) or 0] == true
end
local function status(rank, pace)
    if not (rank and pace) then return nil end
    if pace - rank >= BEHIND then return 'behind', format('%d behind', pace - rank) end
    if rank > pace then return 'ahead', 'ahead' end
    return 'on pace', 'on pace'
end
-- "Wool Cloth", "Silk Cloth" -> "wool and silk cloth"; other names as they are.
local function itemsText(names)
    local tail, firsts = nil, {}
    for _, n in ipairs(names) do
        local first, last = tostring(n):match('^(%S+) (%S+)$')
        if not last or tail and last ~= tail then tail = nil break end
        tail, firsts[#firsts + 1] = last, first:lower()
    end
    if tail and #firsts > 1 then return list(firsts) .. ' ' .. tail:lower() end
    return list(names)
end
local function start(id) return {label = 'Start', act = 'start', row = id} end
local function skip(id) return {label = 'Skip', act = 'skip', row = id} end

-- The session's short line: "Buy Empty Vials, craft to 75 (the cap until level 10). About 38 herbs kept for later."
local KEPT_WORD = {Alchemy = 'herbs', Tailoring = 'cloth', Leatherworking = 'leather', ['First Aid'] = 'cloth'}
local function sessionWhy(p, rows)
    local buys, session = {}, nil
    for _, r in ipairs(rows) do
        if r.craftSession == 'buy' or r.craftSession == 'recipe' then
            buys[#buys + 1] = (tostring(r.title):gsub('^Buy %d+ ', ''):gsub('^Buy ', ''))
        elseif r.craftSession == 'session' then session = session or r end
    end
    local parts = {}
    if session and session.sessionTo then
        local why = session.sessionReason or NONE
        local paren = why.kind == 'level' and format(' (the cap until level %d)', why.level)
            or why.kind == 'trainer' and format(' (then train %s)', RANK[why.rank] or 'the next rank')
            or why.kind == 'special' and format(' (then %s)', tostring(why.title)) or ''
        local craft = format('craft to %s%d%s', session.sessionSure == false and 'about ' or '', session.sessionTo, paren)
        parts[1] = (#buys > 0 and ('Buy ' .. list(buys, 2) .. ', ' .. craft) or (craft:gsub('^c', 'C'))) .. '.'
        if (session.sessionKept or 0) > 0 then
            parts[2] = format('About %d %s kept for later.', session.sessionKept, KEPT_WORD[p] or 'reagents')
        end
    elseif #buys > 0 then
        parts[1] = 'Buy ' .. list(buys, 2) .. ' first.'
    end
    return #parts > 0 and concat(parts, ' ') or nil
end

-- One block. `c` = the inputs PS.Blocks takes, `p` = the profession.
local function block(c, p)
    local sk = c.skills[p]
    local rank, cap = tonumber(sk.rank), tonumber(sk.cap)
    local pace = c.pace and c.pace(p, c.level) or nil
    local b = {profession = p, rank = rank, cap = cap, pace = pace, buttons = {}}
    b.status, b.statusText = status(rank, pace)
    b.head = format('%s %d', p, rank)
    if pace then
        b.paceLine = format('Pace for level %d: %d', c.level, pace)
        if cap and rank >= cap then b.paceLine = b.paceLine .. ' ' .. DOT .. ' capped at ' .. cap end
    end
    local mine = {}
    for _, r in ipairs(c.rows or NONE) do if type(r) == 'table' and r.profession == p then mine[#mine + 1] = r end end
    local function rowsWhere(f) local out = {} for _, r in ipairs(mine) do if f(r) then out[#out + 1] = r end end return out end
    local due
    for _, d in ipairs(c.due or NONE) do if d.profession == p then due = d end end
    local trainedNext = false
    -- 1. A specialization to choose: one button per option, then Skip.
    for _, ch in ipairs(c.choices or NONE) do
        if ch.profession == p and not b.next then
            b.next = 'Next: Choose your ' .. ch.group .. ' specialization'
            b.why = ch.note
            for _, name in ipairs(ch.options) do
                b.buttons[#b.buttons + 1] = {label = name, act = 'pick', group = ch.group, name = name}
            end
            b.buttons[#b.buttons + 1] = {label = 'Skip', act = 'skipSpec', group = ch.group}
        end
    end
    -- 2. A training errand in this town (or a rank book to buy or use).
    if not b.next then
        local t = rowsWhere(function(r) return r.trainErrand end)[1]
        if t then
            local town = townOf(t.townKey)
            local who = type(t.detail) == 'string' and t.detail:match('^(.-) ' .. DOT) or nil
            if t.trainErrand == 'rank' and due then
                b.next = format('Next: Train %s%s %s %s', due.rank, who and (' from ' .. who) or '', DOT, town or 'here')
                b.why = format('%s %d of %d: a Hub errand here.', p, rank, cap or rank)
            else
                b.next = 'Next: ' .. t.title
                b.why = t.detail
            end
            b.buttons = {start(t.id), skip(t.id)}
            trainedNext = true
        end
    end
    -- 3. A Profession trip to a faraway trainer.
    if not b.next and c.profTrip and c.profTrip.profession == p and not c.profTrip.trained then
        local trip = c.profTrip
        b.next = format('Next: Profession trip to %s', trip.site.town)
        b.why = format('Train %s with %s; the other errands in %s come along.', trip.rank, trip.site.name, trip.site.town)
        local id = trip.trainID
        local present = false
        for _, r in ipairs(c.rows or NONE) do if r.id == id then present = true end end
        if present then b.buttons = {start(id), skip(id)} end
        trainedNext = true
    end
    -- 4. Annora inside Uldaman: planned with an Uldaman run, like a Critical quest.
    if not b.next and due and due.how == 'dungeon' and not c.annoraSkipped then
        b.next = format('Next: Train %s from Annora %s %s', due.rank, DOT, due.dungeon or 'Uldaman')
        local how = format('planned with an %s run, like a Critical quest.', due.dungeon or 'Uldaman')
        b.why = due.stuck and due.gate and format('Stuck at the cap %d levels past %d: %s', c.level - due.gate, due.gate, how)
            or (how:gsub('^p', 'P'))
        if c.dungeonRow then b.buttons = {{label = 'Plan run', act = 'start', row = c.dungeonRow}, {label = 'Skip', act = 'skipAnnora'}} end
        trainedNext = true
    end
    -- 5. A Crafting session in this town.
    if not b.next then
        local rows = rowsWhere(function(r) return r.craftSession and r.craftSession ~= 'sell' and r.craftSession ~= 'missing' end)
        -- Nothing to craft but a missing in-between piece (crafting-plan 24): the step list's line, with Skip only.
        local need = rowsWhere(function(r) return r.craftSession == 'missing' end)[1]
        if not rows[1] and need then
            b.next = 'Next: ' .. tostring(need.title):gsub('^[^:]*: ', '')
            b.why = need.detail
            b.buttons = {skip(need.id)}
        end
        if rows[1] then
            local town, capital = townOf(rows[1].townKey)
            b.next = capital and ('Next: Crafting session here in ' .. town) or ('Next: Crafting session at ' .. tostring(town))
            b.why = sessionWhy(p, rows)
            b.buttons = {start(rows[1].id), skip(rows[1].id)}
            b.session = true
        end
    end
    local gatherer = GATHER_LINE[p] ~= nil
    -- 6. Behind pace: the Gathering trip that carries its reagents (or the note that no route can).
    for _, n in ipairs(c.notes or NONE) do
        if n.profession == p then
            local names = {}
            for _, item in ipairs(n.items) do names[#names + 1] = c.itemName and c.itemName(item) or ('Item ' .. item) end
            b.note = format('No route for %s: the Auction House or a friend.', itemsText(names))
        end
    end
    local behind = b.status == 'behind' and (not cap or rank < cap)
    local trip = c.gatherTrip
    if not b.next and behind and not gatherer and not b.note then
        if trip and trip.supplies and trip.supplies[1] then
            local names = {}
            for _, sp in ipairs(trip.supplies) do names[#names + 1] = c.itemName and c.itemName(sp.item) or ('Item ' .. sp.item) end
            b.next = 'Next: Gathering trip for ' .. itemsText(names)
            b.why = format('Farm route: %s, then back to %s.', tostring(trip.name), trip.back and trip.back.name or 'the Hub')
            if c.tripRow then b.buttons = {start(c.tripRow), skip(c.tripRow)} end
        else
            b.next = 'Next: Gathering trip from the next Hub'
            b.why = 'Farm route picked when it starts.'
        end
    end
    -- 7. Training due in another town (no errand here, no trip): said, no buttons.
    if not b.next and due and not gatherer then
        if due.how == 'trainer' then
            local s = due.trainers and due.trainers[1]
            b.next = format('Next: Train %s %s %s', due.rank, DOT, s and s.town or 'a trainer')
            b.why = format('A Hub errand in %s.', s and s.town or 'a town with the trainer')
        elseif due.how == 'book' then
            b.next = due.inBags and ('Next: Use ' .. due.book.name) or ('Next: Buy ' .. due.book.name)
            b.why = due.inBags and 'In your bags.' or 'From its vendor at the next town that has it.'
        elseif due.how == 'quest' then
            b.next = format('Next: %s for %s', due.quest, due.rank)
            b.why = 'A Profession trip once the level allows it.'
        end
        trainedNext = true
    end
    -- 8. Gathering professions: the ring (and Gathering trips) look after them.
    if not b.next and gatherer then
        if trip and trip.kind == p then
            b.next = format('Gathering trip around %s, to %d', tostring(trip.name), tonumber(trip.goal) or 0)
        else
            b.next = GATHER_LINE[p]
        end
        b.plain = true
        b.buttons = {}
    end
    if not b.next then
        b.next = 'Next: Crafting session at the next Hub or city'
        b.why = 'Uses what your bags hold then.'
    end
    -- "Then:" the next trainer rank, once the level allows it and before it is due. Not under a Crafting session: its
    -- line already says where it ends (the picture's enchanter).
    local newCap = cap and NEXT_CAP[cap]
    if not trainedNext and not gatherer and not b.session and newCap and RANK_LEVEL[newCap] and c.level >= RANK_LEVEL[newCap] and not due
        and rank < rankSkill(newCap) and c.trainersFor and p ~= 'Cooking' and p ~= 'First Aid' then
        local t = c.trainersFor(p, newCap, c.faction)
        if t and t[1] and not t.dungeon then
            b.thenLine = format('Then: Train %s at %d %s %s', RANK[newCap], rankSkill(newCap), DOT, t[1].town or t[1].name)
            b.thenWhy = format('A Hub errand once you reach %d.', rankSkill(newCap))
        end
    end
    return b
end

-- The blocks, in GF's order (crafts, gathering, Cooking / First Aid / Fishing). Inputs:
-- level, faction, skills {[p] = {rank, cap}}, pace(p, level), rows (the step list's rows), due (TrainingErrands T.Due),
-- choices {{group, profession, options = {name...}, note}}, notes (GatheringTrips notes), gatherTrip (G.trip) and
-- tripRow (its first row's id), profTrip (ProfessionTrips PT.trip), dungeonRow (the Uldaman run's first step),
-- annoraSkipped, trainersFor(p, newCap, faction), itemName(item).
function PS.Blocks(c)
    local out = {}
    if type(c) ~= 'table' or type(c.skills) ~= 'table' then return out end
    c.level = tonumber(c.level) or 1
    for _, p in ipairs(ORDER) do
        local sk = c.skills[p]
        if type(sk) == 'table' and (tonumber(sk.rank) or 0) > 0 then out[#out + 1] = block(c, p) end
    end
    return out
end

-- The lines a block prints (the chat fallback and replays).
function PS.Lines(b)
    local out = {b.head .. (b.statusText and ('  [' .. b.statusText .. ']') or '')}
    if b.paceLine then out[#out + 1] = b.paceLine end
    out[#out + 1] = b.next
    if b.why then out[#out + 1] = b.why end
    if b.note then out[#out + 1] = b.note end
    if b.buttons[1] then
        local labels = {}
        for i, x in ipairs(b.buttons) do labels[i] = '[' .. x.label .. ']' end
        out[#out + 1] = concat(labels, ' ')
    end
    if b.thenLine then out[#out + 1] = b.thenLine end
    if b.thenWhy then out[#out + 1] = b.thenWhy end
    return out
end

-- ---------------------------------------------------------------- the live character
-- The step list's rows, with the steps inside its cards ("At <Hub>", a Gathering trip, a Profession trip) taken out.
local function stepRows()
    local guide = ns.ProfessionGuide
    local out = {}
    for _, node in ipairs(guide and type(guide.steps) == 'table' and guide.steps or NONE) do
        if type(node) == 'table' then
            out[#out + 1] = node
            for _, section in ipairs(node.routeGroup and node.routeGroup.sections or NONE) do
                for _, action in ipairs(section.actions or NONE) do
                    if type(action.row) == 'table' then out[#out + 1] = action.row end
                end
            end
        end
    end
    return out
end
PS.StepRows = stepRows
function PS.Live()
    local T, PT, G, P, E = ns.TrainingErrands, ns.ProfessionTrips, ns.GatheringTrips, ns.QuestPlan, ns.Forever
    local l = T and T.Current and T.Current()
    if not l then return nil end
    local rows = stepRows()
    local c = {level = l.level, faction = l.faction, skills = l.skills, rows = rows,
        pace = P and P.ProfessionPace, due = T.Due(l), trainersFor = T.TrainersFor,
        itemName = G and G.ItemName or function(id) return 'Item ' .. id end}
    -- The specialization choices offered now (the step list's choice rows).
    local groups, choices = {}, {}
    for _, r in ipairs(rows) do
        if type(r) == 'table' and r.specGroup and r.specChoice then
            local ch = groups[r.specGroup]
            if not ch then
                for _, def in ipairs(PT and PT.CHOICES or NONE) do
                    if def.group == r.specGroup then ch = {group = def.group, profession = def.profession, note = def.note, options = {}} end
                end
                if ch then groups[r.specGroup], choices[#choices + 1] = ch, ch end
            end
            if ch then ch.options[#ch.options + 1] = r.specChoice end
        end
    end
    c.choices = choices
    local s = E and E.state
    if G and G.BehindNeeds and type(s) == 'table' then
        local ok, _, notes = pcall(G.BehindNeeds, s)
        c.notes = ok and notes or nil
    end
    c.gatherTrip = G and G.trip
    for _, r in ipairs(rows) do
        if type(r) == 'table' and r._gathering then c.tripRow = r.id break end
    end
    c.profTrip = PT and PT.trip
    local plan = P and P.last
    for _, b in ipairs(plan and plan.blocks or NONE) do
        if b.dungeon and b.dungeon.name == 'Uldaman' and b.route and b.route[1] and b.route[1].row then
            c.dungeonRow = b.route[1].row.id
            break
        end
    end
    c.annoraSkipped = PT and PT.AnnoraSkipped and PT.AnnoraSkipped(s) or false
    return c
end
-- The section for "The plan" page: {title = 'Professions', blocks, lines, printed}, or nil without professions.
function PS.Section(c)
    c = c or PS.Live()
    local blocks = c and PS.Blocks(c) or NONE
    if not blocks[1] then return nil end
    local printed = {}
    for _, b in ipairs(blocks) do for _, line in ipairs(PS.Lines(b)) do printed[#printed + 1] = line end end
    return {title = 'Professions', blocks = blocks, lines = {}, printed = printed}
end

-- ---------------------------------------------------------------- the buttons
-- Start: the step selected in the step list, the page closed so it shows. Skip: the step list's own Skip on it.
-- Pick / Skip of a specialization: as the step list's Pick and Skip. Returns whether it acted.
function PS.Act(button)
    if type(button) ~= 'table' then return false end
    local N, PT, guide, E = ns.NormalUI, ns.ProfessionTrips, ns.ProfessionGuide, ns.Forever
    local pages = ns.GFPages
    if button.act == 'start' or button.act == 'skip' then
        if not (N and N.SelectStep and N.SelectStep(button.row)) then return false end
        if button.act == 'start' then
            if pages and pages.Hide then pages.Hide() end
            return true
        end
        if guide and guide.Skip then guide.Skip() end
        if N.Resync then N.Resync() end
    elseif button.act == 'pick' and PT and PT.Pick then
        PT.Pick(button.group, button.name)
    elseif button.act == 'skipSpec' and PT and PT.Skip then
        PT.Skip('spec:' .. button.group, E and E.state)
    elseif button.act == 'skipAnnora' and PT and PT.SkipAnnora then
        PT.SkipAnnora(E and E.state)
    else
        return false
    end
    if button.act ~= 'skip' then
        if guide and guide.Refresh then guide.Refresh() end
        if N and N.Resync then N.Resync() end
    end
    if pages and pages.IsShown and pages.IsShown() and pages.Show then pages.Show('plan') end
    return true
end
