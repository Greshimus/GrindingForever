-- Training errands and the Training nudge (crafting plan ticket 09, owner 2026-12-08).
-- From about 10 points below a rank cap, once the character's level allows the rank, "Train <rank> <profession>" is a
-- Hub errand at a Hub (or capital) whose trainer teaches it. With no trainer on the ring, the next trip that goes to a
-- town with one takes it along (a line on that trip). Rank books are "Buy <book>" errands at their vendor's town, or
-- "Use <book>" once in the bags. Stuck at the cap 5+ levels past the rank's level: the Training nudge, one line under
-- every Hub heading. Quest ranks and faraway trainers get the nudge line; their trips are ticket 10's.
-- Pure planning here: no game calls. Main.lua gives the state (ns.TrainingLive) and shows the rows; RingPlan.lua the
-- lines.
local _, ns = ...
local T = {}
ns.TrainingErrands = T

local format, concat = string.format, table.concat
local NONE = {}
local NUDGE_LEVELS = 5
local EARLY = 10
T.NUDGE_LEVELS, T.EARLY = NUDGE_LEVELS, EARLY

local RANK = {[150] = 'Journeyman', [225] = 'Expert', [300] = 'Artisan'}
T.RANK = RANK
local SKILL_IDS = {Alchemy = 171, Blacksmithing = 164, Cooking = 185, Enchanting = 333, Engineering = 202,
    ['First Aid'] = 129, Fishing = 356, Herbalism = 182, Leatherworking = 165, Mining = 186, Skinning = 393, Tailoring = 197}
local ORDER = {'Alchemy', 'Blacksmithing', 'Cooking', 'Enchanting', 'Engineering', 'First Aid', 'Fishing', 'Herbalism',
    'Leatherworking', 'Mining', 'Skinning', 'Tailoring'}
local GATHERING = {Herbalism = true, Mining = true, Skinning = true}
local SECONDARY = {Cooking = true, ['First Aid'] = true, Fishing = true}
-- The level each rank needs (ticket 03, section 1): crafting and secondary; gathering lower, Journeyman none.
local LEVEL = {[150] = 10, [225] = 20, [300] = 35}
local GATHER_LEVEL = {[150] = 0, [225] = 10, [300] = 25}
local CAPITAL = {[1453] = 'Stormwind City', [1454] = 'Orgrimmar', [1455] = 'Ironforge', [1456] = 'Thunder Bluff',
    [1457] = 'Darnassus', [1458] = 'Undercity'}

local function site(npc, name, mapID, x, y, town, faction)
    return {npcID = npc, name = name, mapID = mapID, x = x, y = y, town = town, faction = faction}
end
-- Expert and Artisan trainers of the six crafts (ticket 03, section 2; GF's own list). Capital trainers first, so the
-- nudge names a city where there is one. A spot without coordinates is somewhere in its capital.
local SHUROME = site(nil, 'Master Mycologist Shurome', 1448, 51.4, 82.0, 'Felwood', 'Both')
local RANK_TRAINERS = {
    Alchemy = {
        [225] = {site(nil, 'Doctor Herbert Halsey', 1458, 47.8, 73.3, 'Undercity', 'Horde'),
            site(nil, 'Ainethil', 1457, 54.9, 24.0, 'Darnassus', 'Alliance'), SHUROME},
        [300] = {site(nil, 'Rogvar', 1435, 48.5, 55.9, 'Stonard', 'Horde'),
            site(nil, 'Kylanna Windwhisper', 1444, 32.6, 43.8, 'Feathermoon Stronghold', 'Alliance'), SHUROME},
    },
    Blacksmithing = {
        [225] = {site(nil, 'Saru Steelfury', 1454, 82.4, 23.0, 'Orgrimmar', 'Horde'),
            site(nil, 'Bengus Deepforge', 1455, 52.6, 41.5, 'Ironforge', 'Alliance')},
        [300] = {site(nil, 'Brikk Keencraft', 1434, 29.0, 75.6, 'Booty Bay', 'Both')},
    },
    Enchanting = {
        [225] = {site(11074, 'Hgarth', 1442, 49.2, 57.2, 'Sun Rock Retreat', 'Horde'),
            site(nil, 'Kitta Firewind', 1429, 64.9, 70.7, 'Tower of Azora', 'Alliance')},
        -- Annora is inside Uldaman: never a solo trip, only named (Critical quest treatment, ticket 10).
        [300] = {dungeon = 'Annora, inside Uldaman'},
    },
    Engineering = {
        [225] = {site(nil, 'Roxxik', 1454, nil, nil, 'Orgrimmar', 'Horde'),
            site(nil, 'Springspindle Fizzlegear', 1455, 68.5, 43.5, 'Ironforge', 'Alliance')},
        [300] = {site(nil, 'Buzzek Bracketswing', 1446, 52.2, 27.6, 'Gadgetzan', 'Both')},
    },
    Leatherworking = {
        [225] = {site(nil, 'Una', 1456, 41.5, 42.5, 'Thunder Bluff', 'Horde'),
            site(nil, 'Telonis', 1457, 30.6, 51.4, 'Darnassus', 'Alliance')},
        [300] = {site(nil, 'Hahrana Ironhide', 1444, 74.4, 43.1, 'Camp Mojache', 'Horde'),
            site(nil, 'Drakk Stonehand', 1425, 13.4, 43.4, 'Aerie Peak', 'Alliance')},
    },
    Tailoring = {
        [225] = {site(4576, 'Josef Gregorian', 1458, 70.76, 30.69, 'Undercity', 'Horde'),
            site(nil, 'Georgio Bolero', 1453, nil, nil, 'Stormwind City', 'Alliance')},
        [300] = {site(nil, 'Daryl Stack', 1424, 63.6, 20.8, 'Tarren Mill', 'Horde'),
            site(nil, 'Timothy Worthington', 1445, 66.2, 51.6, 'Theramore Isle', 'Alliance')},
    },
}
T.RANK_TRAINERS = RANK_TRAINERS
-- Expert rank books (ticket 03, section 3): bought from a vendor, used from the bags.
local BOOKS = {
    Cooking = {itemID = 16072, name = 'Expert Cookbook', skill = 125, level = 0,
        vendors = {site(nil, 'Wulan', 1443, 26.2, 69.7, 'Shadowprey Village', 'Horde'),
            site(nil, 'Shandrina', 1440, 49.5, 67.1, 'Ashenvale', 'Alliance')}},
    ['First Aid'] = {itemID = 16084, name = 'Expert First Aid - Under Wraps', skill = 125, level = 0,
        vendors = {site(nil, "Balai Lok'Wein", 1445, 36.5, 30.4, 'Brackenwall Village', 'Horde'),
            site(nil, 'Deneb Walker', 1417, 27.0, 58.8, 'Stromgarde', 'Alliance')}},
    Fishing = {itemID = 16083, name = 'Expert Fishing - The Bass and You', skill = 125, level = 20,
        vendors = {site(nil, 'Old Man Heming', 1434, 27.4, 77.2, 'Booty Bay', 'Both')}},
}
T.BOOKS = BOOKS
-- Artisan of the secondary professions comes from a quest (Profession trip, ticket 10).
local QUESTS = {Cooking = 'Clamlette Surprise', ['First Aid'] = 'Triage', Fishing = 'Nat Pagle, Angler Extreme'}

local function sides(s, faction)
    return s.faction == nil or s.faction == 'Both' or s.faction == 'Neutral' or s.faction == faction
end
-- What a trainer from GF's roster can teach, from the title: Apprentice trainers only Apprentice, Junior ones up to
-- Journeyman; every other gathering or secondary trainer every trainer rank. Crafts' Expert and Artisan: RANK_TRAINERS.
local function rosterTeaches(role, newCap, profession)
    role = tostring(role or '')
    if role:find('Apprentice') then return false end
    if newCap <= 150 then return true end
    if role:find('Junior') then return false end
    return GATHERING[profession] == true or SECONDARY[profession] == true
end
-- A trainer of GF's own list with the roster's record of the same trainer (crafting-plan 25): its npc and spot
-- (Polestar's, which the session uses too), or the list's own when the roster has no record.
local function fromRoster(list, s)
    for _, e in ipairs(s.name and list or NONE) do
        if e.name == s.name and e.mapID == s.mapID then
            local out = {}
            for k, v in pairs(s) do out[k] = v end
            out.npcID, out.x, out.y = e.npcID, e.x, e.y
            return out
        end
    end
    return s
end
-- Every trainer (for the character's faction) who teaches this rank.
local function trainersFor(profession, newCap, faction)
    local out = {}
    local fixed = RANK_TRAINERS[profession] and RANK_TRAINERS[profession][newCap]
    local roster = ns.ProfessionOnboardingTrainers or NONE
    if fixed then
        for _, s in ipairs(fixed) do
            if sides(s, faction) then out[#out + 1] = fromRoster(roster[SKILL_IDS[profession]], s) end
        end
        return out
    end
    local capitals, rest = {}, {}
    for _, s in ipairs(roster[SKILL_IDS[profession]] or NONE) do
        if sides(s, faction) and rosterTeaches(s.role, newCap, profession) then
            local entry = {npcID = s.npcID, name = s.name, mapID = s.mapID, x = s.x, y = s.y, faction = s.faction,
                town = CAPITAL[s.mapID] or s.zone}
            if CAPITAL[s.mapID] then capitals[#capitals + 1] = entry else rest[#rest + 1] = entry end
        end
    end
    for _, s in ipairs(rest) do capitals[#capitals + 1] = s end
    return capitals
end
T.TrainersFor = trainersFor

local function count(state, item)
    local c = state.count
    if type(c) == 'function' then return tonumber(c(item)) or 0 end
    return type(c) == 'table' and tonumber(c[item]) or 0
end

-- The training each profession has due now (within EARLY points of its cap, the level met), in a fixed order.
-- state: level, faction, skills {[profession] = {rank, cap}}, count (function or table: item -> number in bags).
-- Each: {profession, cap, newCap, rank, gate (level), stuck, nudge, how = 'trainer'|'book'|'quest'|'dungeon',
-- trainers, book, quest, dungeon}.
function T.Due(state)
    local out = {}
    if type(state) ~= 'table' then return out end
    local level, skills = tonumber(state.level) or 1, state.skills or NONE
    for _, p in ipairs(ORDER) do
        local sk = skills[p]
        local rank, cap = sk and tonumber(sk.rank), sk and tonumber(sk.cap)
        local newCap = cap and ({[75] = 150, [150] = 225, [225] = 300})[cap]
        if rank and newCap and rank > 0 and rank >= cap - EARLY then
            local gate = (GATHERING[p] and GATHER_LEVEL or LEVEL)[newCap]
            local d = {profession = p, cap = cap, newCap = newCap, rank = RANK[newCap], skill = rank}
            if SECONDARY[p] and newCap == 225 then
                d.how, d.book = 'book', BOOKS[p]
                gate = BOOKS[p].level
                d.inBags = count(state, BOOKS[p].itemID) > 0
            elseif SECONDARY[p] and newCap == 300 then
                d.how, d.quest = 'quest', QUESTS[p]
            elseif RANK_TRAINERS[p] and RANK_TRAINERS[p][newCap] and RANK_TRAINERS[p][newCap].dungeon then
                d.how, d.dungeon = 'dungeon', RANK_TRAINERS[p][newCap].dungeon
            else
                d.how, d.trainers = 'trainer', trainersFor(p, newCap, state.faction)
            end
            d.gate = gate
            if level >= gate then
                d.stuck = rank >= cap
                d.nudge = d.stuck and level >= gate + NUDGE_LEVELS
                out[#out + 1] = d
            end
        end
    end
    return out
end

-- ---------------------------------------------------------------- rows at a Hub or capital
local ID = 'gf-train:'
local function here(town, s)
    if not s or s.mapID ~= town.mapID then return false end
    if town.capital then return true end
    if not (s.x and s.y) then return false end
    return town.near ~= nil and town.near(s) == true
end
-- The training errands at this town ({key, name, mapID, capital, near(site)}), in T.Due's order.
function T.Rows(state, town, due)
    local rows = {}
    if type(town) ~= 'table' then return rows end
    due = due or T.Due(state)
    for _, d in ipairs(due) do
        local p = d.profession
        local where = format('%s %d of %d', p, d.skill, d.cap)
        local function row(kind, title, detail, s)
            rows[#rows + 1] = {id = ID .. kind .. ':' .. p .. ':' .. d.newCap, kind = 'profession', integratedProfession = true,
                hubErrand = true, trainErrand = kind, category = 'Crafting', craftReady = true, profession = p,
                townKey = town.key, title = title, detail = detail, body = detail, itemID = d.book and d.book.itemID or nil,
                destination = s and s.x and {mapID = s.mapID, x = s.x, y = s.y, name = s.name} or nil}
        end
        if d.how == 'trainer' then
            for _, s in ipairs(d.trainers) do
                if here(town, s) then
                    row('rank', format('Train %s %s', d.rank, p),
                        format('%s \194\183 %s, level %d', s.name, where, tonumber(state.level) or 1), s)
                    break
                end
            end
        elseif d.how == 'book' then
            if d.inBags then
                if d.skill >= d.book.skill then row('use', 'Use ' .. d.book.name, 'In your bags \194\183 ' .. where) end
            else
                for _, s in ipairs(d.book.vendors) do
                    if sides(s, state.faction) and here(town, s) then
                        row('book', 'Buy ' .. d.book.name, s.name .. ' \194\183 ' .. where, s)
                        break
                    end
                end
            end
        end
    end
    -- New class abilities the money covers, at a class trainer in this town (zone-rings 29, Q3: a Town on the ring
    -- under way covering every due reason makes this Hub errand instead of a Capital visit).
    local c = state.classTraining
    if type(c) == 'table' and (c.count or 0) > 0 and c.affordable then
        for _, s in ipairs(c.trainers or NONE) do
            if sides(s, state.faction) and here(town, s) then
                rows[#rows + 1] = {id = ID .. 'class:' .. tostring(state.level), kind = 'profession', integratedProfession = true,
                    hubErrand = true, trainErrand = 'class', category = 'Questing', craftReady = true, profession = 'class',
                    townKey = town.key, title = 'Train at ' .. s.name, detail = c.text, body = c.text,
                    destination = s.x and {mapID = s.mapID, x = s.x, y = s.y, name = s.name} or nil}
                break
            end
        end
    end
    return rows
end

-- ---------------------------------------------------------------- the Training nudge
local function stuckText(d)
    if d.gate and d.gate > 0 then return format('%s stuck at %d since level %d', d.profession, d.cap, d.gate) end
    return format('%s stuck at %d', d.profession, d.cap)
end
local function nudgeLine(d, faction)
    local head = stuckText(d)
    if d.how == 'trainer' then
        local s = d.trainers[1]
        return format('%s: train %s, %s.', head, d.rank, s and s.town or 'a trainer')
    elseif d.how == 'book' then
        if d.inBags then return format('%s: use %s from your bags.', head, d.book.name) end
        for _, s in ipairs(d.book.vendors) do
            if sides(s, faction) then return format('%s: buy %s, %s.', head, d.book.name, s.town) end
        end
        return format('%s: buy %s.', head, d.book.name)
    elseif d.how == 'quest' then
        return format('%s: the quest %s unlocks %s.', head, d.quest, d.rank)
    elseif d.how == 'dungeon' then
        return format('%s: train %s with %s.', head, d.rank, d.dungeon)
    end
end
-- The nudge lines (one per profession stuck 5+ levels past its rank's level), or nil.
function T.NudgeLines(state, due)
    due = due or T.Due(state)
    local lines = {}
    for _, d in ipairs(due) do
        if d.nudge then lines[#lines + 1] = nudgeLine(d, state.faction) end
    end
    return #lines > 0 and lines or nil
end
-- The heading note for every Hub: the nudge lines in GF's red-brown, then `extra` (the flight-path line) as it was.
T.COLOR = '|cff802812'
function T.HeadingNote(lines, extra)
    if not lines then return extra end
    local out = {}
    for _, line in ipairs(lines) do out[#out + 1] = T.COLOR .. line .. '|r' end
    if extra then out[#out + 1] = extra end
    return concat(out, '\n')
end

-- ---------------------------------------------------------------- trips that go to a town with the trainer
-- "Plan: train Expert Tailoring at Josef Gregorian while you're in Undercity." for a trip whose stops are in that town
-- (`inTown(site)`), or nil. Books: "Plan: buy Expert Cookbook from Wulan while you're in Desolace."
function T.TripLine(state, inTown, zone, due)
    if type(inTown) ~= 'function' then return nil end
    due = due or T.Due(state)
    local lines = {}
    for _, d in ipairs(due) do
        local list = d.how == 'trainer' and d.trainers or d.how == 'book' and not d.inBags and d.book.vendors or NONE
        for _, s in ipairs(list) do
            if sides(s, state.faction) and inTown({mapID = s.mapID, x = s.x or 50, y = s.y or 50}) then
                lines[#lines + 1] = d.how == 'book'
                    and format('Plan: buy %s from %s while you\'re in %s.', d.book.name, s.name, tostring(zone))
                    or format('Plan: train %s %s at %s while you\'re in %s.', d.rank, d.profession, s.name, tostring(zone))
                break
            end
        end
    end
    return #lines > 0 and concat(lines, ' ') or nil
end

-- The character's state for T.Due (level, faction, skills, count): Main.lua's ns.TrainingLive (T.Live in replays).
function T.Current()
    local live = T.Live or ns.TrainingLive
    if type(live) ~= 'function' then return nil end
    local ok, s = pcall(live)
    return ok and type(s) == 'table' and s or nil
end
