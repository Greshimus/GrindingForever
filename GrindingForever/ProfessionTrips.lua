-- Profession trips and specializations (crafting plan ticket 10, owner's picture OK 2026-12-08).
-- A Profession trip leaves the Zone ring at the next Hub, like a Class trip (zone rings ticket 19), and rejoins at the
-- nearest Hub:
-- - Quest ranks (Triage, Clamlette Surprise, Nat Pagle: skill 225 and level 35) and a picked specialization's chain are
--   quest chains (CHAINS below). RingPlan.lua plans them with the Class trip machinery: first step to reward, the errands
--   in each town, merged into a Class trip whose stops are in the same town. They go after a Critical quest's trip.
-- - A faraway trainer (no capital of the character's faction teaches the rank: Shurome or Rogvar, Hgarth, Brikk, Buzzek,
--   Hahrana, Daryl Stack and their Alliance twins) is a trip of its own once the skill is at the cap and the level
--   allows the rank (Buzzek from Engineering 200: he teaches the recipes from 200 up): the nearest such trainer, the
--   pickups and hand-ins in that town, back to the Hub of the ring left nearest the trainer. A trip that already goes to
--   that town (a Class trip, a dungeon trip) takes the training along instead.
-- - Annora (inside Uldaman) is never a solo trip: a step inside on an Uldaman run, and a line on Uldaman's dungeon trip.
-- - Skip puts a trip away until the next zone's Hub; under the Training nudge (stuck 5+ levels past the gate) until the
--   next Hub.
-- Specializations: when eligible, the choice shows in the step list with GF's own short facts, one row per option. The
-- player picks (Done reads "Pick") or skips (offered again at the next Hub); starting a chain in the game, or knowing the
-- specialization, counts as the pick. GF never picks.
local _, ns = ...
local P, E, R = ns.QuestPlan, ns.Forever, ns.RingPlan
if not (P and E and R) then return end

local PT = {}
ns.ProfessionTrips = PT
local format, concat, huge = string.format, table.concat, math.huge
local pairs, ipairs, type, tonumber = pairs, ipairs, type, tonumber
local NONE = {}
local DOT = '\194\183'
local ID = 'gf-plan:proftrip:'
local SPEC_ID = 'gf-plan:spec:'
local TOWN_YARDS, ARRIVE_YARDS = 250, 60
local CAPITAL = {[1453] = true, [1454] = true, [1455] = true, [1456] = true, [1457] = true, [1458] = true}

-- ---------------------------------------------------------------- the quest chains (ticket 03's facts, both factions)
-- key, profession, skill and level (both needed), faction, quests in chain order (same `steps` = alternatives),
-- finals (handed in = done), spells (known = done), name (for the Plan line), spec (only once picked).
local CHAINS = {
    {key = 'prof-firstaid-H', profession = 'First Aid', skill = 225, level = 35, faction = 'Horde', name = 'Triage', rank = 300,
        quests = {6623, 6622}, steps = {1, 2}, finals = {6622}},
    {key = 'prof-firstaid-A', profession = 'First Aid', skill = 225, level = 35, faction = 'Alliance', name = 'Triage', rank = 300,
        quests = {6625, 6624}, steps = {1, 2}, finals = {6624}},
    {key = 'prof-cooking-H', profession = 'Cooking', skill = 225, level = 35, faction = 'Horde', name = 'Clamlette Surprise', rank = 300,
        quests = {6611, 6610}, steps = {1, 2}, finals = {6610}},
    {key = 'prof-cooking-A', profession = 'Cooking', skill = 225, level = 35, faction = 'Alliance', name = 'Clamlette Surprise', rank = 300,
        quests = {6612, 6610}, steps = {1, 2}, finals = {6610}},
    {key = 'prof-fishing-H', profession = 'Fishing', skill = 225, level = 35, faction = 'Horde', name = 'Nat Pagle, Angler Extreme', rank = 300,
        quests = {6608, 6607}, steps = {1, 2}, finals = {6607}},
    {key = 'prof-fishing-A', profession = 'Fishing', skill = 225, level = 35, faction = 'Alliance', name = 'Nat Pagle, Angler Extreme', rank = 300,
        quests = {6609, 6607}, steps = {1, 2}, finals = {6607}},
    {key = 'spec-armorsmith-H', profession = 'Blacksmithing', skill = 200, level = 40, faction = 'Horde', spec = 'Armorsmith',
        quests = {5301}, steps = {1}, finals = {5301}, spells = {9788}},
    {key = 'spec-armorsmith-A', profession = 'Blacksmithing', skill = 200, level = 40, faction = 'Alliance', spec = 'Armorsmith',
        quests = {5283}, steps = {1}, finals = {5283}, spells = {9788}},
    {key = 'spec-weaponsmith-H', profession = 'Blacksmithing', skill = 200, level = 40, faction = 'Horde', spec = 'Weaponsmith',
        quests = {5302}, steps = {1}, finals = {5302}, spells = {9787}},
    {key = 'spec-weaponsmith-A', profession = 'Blacksmithing', skill = 200, level = 40, faction = 'Alliance', spec = 'Weaponsmith',
        quests = {5284}, steps = {1}, finals = {5284}, spells = {9787}},
    {key = 'spec-dragonscale-H', profession = 'Leatherworking', skill = 225, level = 40, faction = 'Horde', spec = 'Dragonscale',
        quests = {5145}, steps = {1}, finals = {5145}, spells = {10656}},
    {key = 'spec-dragonscale-A', profession = 'Leatherworking', skill = 225, level = 40, faction = 'Alliance', spec = 'Dragonscale',
        quests = {5141}, steps = {1}, finals = {5141}, spells = {10656}},
    {key = 'spec-elemental-H', profession = 'Leatherworking', skill = 225, level = 40, faction = 'Horde', spec = 'Elemental',
        quests = {5146}, steps = {1}, finals = {5146}, spells = {10658}},
    {key = 'spec-elemental-A', profession = 'Leatherworking', skill = 225, level = 40, faction = 'Alliance', spec = 'Elemental',
        quests = {5144}, steps = {1}, finals = {5144}, spells = {10658}},
    -- Tribal: the six Wild Leather quests in Feralas, Master of the Wild Leather at the capital trainer, then the trainer.
    {key = 'spec-tribal-H', profession = 'Leatherworking', skill = 225, level = 40, faction = 'Horde', spec = 'Tribal',
        quests = {2854, 2855, 2856, 2857, 2858, 2859, 2860, 5148}, steps = {1, 2, 2, 2, 3, 3, 4, 5}, finals = {5148}, spells = {10660}},
    {key = 'spec-tribal-A', profession = 'Leatherworking', skill = 225, level = 40, faction = 'Alliance', spec = 'Tribal',
        quests = {2847, 2848, 2849, 2850, 2851, 2852, 2853, 5143}, steps = {1, 2, 2, 2, 3, 3, 4, 5}, finals = {5143}, spells = {10660}},
    {key = 'spec-gnomish-H', profession = 'Engineering', skill = 200, level = 30, faction = 'Horde', spec = 'Gnomish',
        quests = {3635, 3637, 3642, 3643}, steps = {1, 1, 2, 3}, finals = {3643}, spells = {20219}},
    {key = 'spec-gnomish-A', profession = 'Engineering', skill = 200, level = 30, faction = 'Alliance', spec = 'Gnomish',
        quests = {3630, 3632, 3634, 3640, 3641}, steps = {1, 1, 1, 2, 3}, finals = {3641}, spells = {20219}},
    {key = 'spec-goblin-H', profession = 'Engineering', skill = 200, level = 30, faction = 'Horde', spec = 'Goblin',
        quests = {3526, 3633, 3638, 3639}, steps = {1, 1, 2, 3}, finals = {3639}, spells = {20222}},
    {key = 'spec-goblin-A', profession = 'Engineering', skill = 200, level = 30, faction = 'Alliance', spec = 'Goblin',
        quests = {3629, 4181, 3633, 3638, 3639}, steps = {1, 1, 1, 2, 3}, finals = {3639}, spells = {20222}},
}
for _, c in ipairs(CHAINS) do c.group = c.key end
PT.CHAINS = CHAINS

-- ---------------------------------------------------------------- the specialization choices (GF's own words)
-- group, profession, skill and level, `after` (a specialization needed first), and each option: name, chain (the
-- chain's spec), the spell that means it's known, the quests that mean it was started, and GF's facts.
local CHOICES = {
    {group = 'Blacksmithing', profession = 'Blacksmithing', skill = 200, level = 40,
        note = 'Optional; not needed to level Blacksmithing. GF never picks for you.',
        options = {
            {name = 'Armorsmith', spell = 9788, quests = {5283, 5301},
                facts = {'Plate armor plans (Mithril Order chain).', 'Bring 4 Ornate Mithril Helm, 2 Boots,',
                    '1 Breastplate to the Armorsmith trainer.'}},
            {name = 'Weaponsmith', spell = 9787, quests = {5284, 5302},
                facts = {'Weapon plans; at 250 Axe, Hammer or Sword.', 'Bring 4 Moonsteel Broadsword, 4 Massive Iron Axe,',
                    '2 Heavy Mithril Axe, 2 Big Black Mace.'}},
        }},
    {group = 'Weaponsmith', profession = 'Blacksmithing', skill = 250, level = 50, after = 'Weaponsmith',
        note = 'In Everlook, Winterspring; each needs an item from a dungeon run. GF never picks for you.',
        options = {
            {name = 'Axesmith', spell = 17041, quests = {5306},
                facts = {'Kilram: Vosh\'gajin\'s Snakestone,', 'Lower Blackrock Spire.'}},
            {name = 'Hammersmith', spell = 17040, quests = {5305, 8869},
                facts = {'Lilith the Lithe: Crimson Hammersmith\'s Apron,', 'Stratholme (living side).'}},
            {name = 'Swordsmith', spell = 17039, quests = {5307},
                facts = {'Seril Scourgebane: Insignia of the Black Guard,', 'Stratholme (undead side).'}},
        }},
    {group = 'Leatherworking', profession = 'Leatherworking', skill = 225, level = 40,
        note = 'One school for good. GF never picks for you.',
        options = {
            {name = 'Dragonscale', spell = 10656, quests = {5141, 5145},
                facts = {'Mail gear. Bring 2 Tough Scorpid Breastplate,', '2 Tough Scorpid Gloves, 10 Worn Dragonscale.'}},
            {name = 'Elemental', spell = 10658, quests = {5144, 5146},
                facts = {'Resistance and agility leather. Bring 2 each', 'of Heart of Fire, Globe of Water, Core of Earth,',
                    'Breath of Wind.'}},
            {name = 'Tribal', spell = 10660, quests = {2847, 2854, 5143, 5148},
                facts = {'Intellect and agility leather (Devilsaur set).', 'First the six Wild Leather quests in Feralas.'}},
        }},
    {group = 'Engineering', profession = 'Engineering', skill = 200, level = 30,
        note = 'Switching later means unlearning Engineering and leveling it back to 200. GF never picks for you.',
        options = {
            {name = 'Gnomish', spell = 20219, quests = {3630, 3632, 3634, 3635, 3637, 3640, 3642},
                facts = {'Gadgets and the Gnomish trinkets.', 'Bring 6 Mithril Tube, 1 Accurate Scope,',
                    '2 Advanced Target Dummy.'}},
            {name = 'Goblin', spell = 20222, quests = {3526, 3629, 3633, 4181},
                facts = {'Bombs and explosives.', 'Bring 20 Big Iron Bomb, 20 Solid Dynamite,', '5 Explosive Sheep.'}},
        }},
}
PT.CHOICES = CHOICES

-- ---------------------------------------------------------------- the character
local function db() return E.db end
local function live()
    local T = ns.TrainingErrands
    return T and T.Current and T.Current() or nil
end
local function skillOf(l, profession)
    local sk = l and type(l.skills) == 'table' and l.skills[profession]
    local rank, cap = type(sk) == 'table' and tonumber(sk.rank), type(sk) == 'table' and tonumber(sk.cap)
    if not (rank and rank > 0) then return nil end
    return rank, cap or 75
end
local function spellKnown(id) return E.Call(IsPlayerSpell, id) == true or E.Call(IsSpellKnown, id) == true end
local function questTouched(s, q)
    local l = type(s) == 'table' and s.quests and s.quests[q]
    return type(s) == 'table' and s.completed and s.completed[q] == true
        or type(l) == 'table' and (l.inLog == true or l.inLog == 1 or l.rewarded == true or l.rewarded == 1)
end
local function levelOf(s, l) return tonumber(type(s) == 'table' and s.level) or tonumber(l and l.level) or 1 end
local function factionOf(s, l) return type(s) == 'table' and s.faction or l and l.faction end

-- The option picked in a choice group: the player's own pick in GF, else the spell known, else a chain started.
function PT.Picked(group, s)
    local d = db()
    local saved = d and type(d.professionSpec) == 'table' and d.professionSpec[group]
    if saved then return saved end
    for _, ch in ipairs(CHOICES) do
        if ch.group == group then
            for _, o in ipairs(ch.options) do
                if spellKnown(o.spell) then return o.name end
                for _, q in ipairs(o.quests) do if questTouched(s or E.state, q) then return o.name end end
            end
        end
    end
end
function PT.Pick(group, name)
    local d = db()
    if not d then return end
    d.professionSpec = type(d.professionSpec) == 'table' and d.professionSpec or {}
    d.professionSpec[group] = name
end

-- ---------------------------------------------------------------- skips (Skip: until the next zone's Hub; nudged: next Hub)
local function hubOf(s) return type(s) == 'table' and type(s.position) == 'table' and R.HubAt(s.position) or nil end
local function skipped(key, s, nudge)
    local d = db()
    local skip = d and type(d.professionTripSkip) == 'table' and d.professionTripSkip[key]
    if type(skip) ~= 'table' then return false end
    local pos, hub = type(s) == 'table' and s.position, hubOf(s)
    local over = hub ~= nil and (type(pos) == 'table' and pos.mapID ~= skip.map or nudge and hub ~= skip.hub)
    if over then d.professionTripSkip[key] = nil return false end
    return true
end
local function skip(key, s)
    local d = db()
    if not d then return end
    d.professionTripSkip = type(d.professionTripSkip) == 'table' and d.professionTripSkip or {}
    local pos = type(s) == 'table' and s.position
    d.professionTripSkip[key] = {map = type(pos) == 'table' and pos.mapID or nil, hub = hubOf(s)}
end
PT.Skip = skip

-- Stuck at the cap 5+ levels past the gate (the Training nudge): offered at every Hub.
local function nudged(profession, l)
    local T = ns.TrainingErrands
    for _, d in ipairs(T and l and T.Due(l) or NONE) do if d.profession == profession and d.nudge then return true end end
    return false
end

-- ---------------------------------------------------------------- the chains due (RingPlan's R.ClassDue)
-- The profession chains this character can run now: the skill and level met, not yet past the rank (quest ranks), the
-- specialization picked (specializations), not skipped. A chain whose next pickup the player skipped records the skip.
function PT.ChainsFor(s)
    local out = {}
    if type(s) ~= 'table' then return out end
    local l = live()
    if not l then return out end
    local level, faction = levelOf(s, l), factionOf(s, l)
    local d = db()
    for _, c in ipairs(CHAINS) do
        local rank, cap = skillOf(l, c.profession)
        if c.faction == faction and rank and rank >= c.skill and level >= c.level and not (c.rank and cap >= c.rank)
            and (not c.spec or PT.Picked(c.profession, s) == c.spec) then
            for _, q in ipairs(c.quests) do
                local id = 'fq:' .. q .. ':accept:0'
                local untilTime = E.StepDeferredUntil and E.StepDeferredUntil(id, true)
                if untilTime and E.Time and untilTime > E.Time() and not (d and d.professionTripSkip and d.professionTripSkip[c.key]) then
                    skip(c.key, s)
                end
            end
            if not skipped(c.key, s, nudged(c.profession, l)) then out[#out + 1] = c end
        end
    end
    return out
end
-- Every chain quest (any faction): never a Stop on a ring (RingPlan's R.ClassQuest).
local index
function PT.Quest(q)
    if not index then
        index = {}
        for _, c in ipairs(CHAINS) do for _, id in ipairs(c.quests) do index[id] = true end end
    end
    return index[q] == true
end
-- The chain's Plan line on the trip's first stop.
function PT.ChainLine(c, s, title, zone)
    local l = live()
    if c.spec then
        return format('Plan: you picked %s, so GF goes for %s now, with the other errands in %s.', c.spec, tostring(title), zone)
    end
    local rank = skillOf(l, c.profession) or c.skill
    return format('Plan: you\'re %s %d and level %d, so GF goes for Artisan %s now (%s), with the other errands in %s.',
        c.profession, rank, levelOf(s, l), c.profession, c.name or tostring(title), zone)
end

-- ---------------------------------------------------------------- faraway trainers
local RANK_NAME = {[150] = 'Journeyman', [225] = 'Expert', [300] = 'Artisan'}
local NEXT = {[75] = 150, [150] = 225, [225] = 300}
local LEVEL = {[150] = 10, [225] = 20, [300] = 35}
-- Buzzek teaches the Artisan recipes from 200 up: his trip is due at Engineering 200.
local EARLY_SKILL = {Engineering = {[300] = 200}}
local function sides(site, faction) return site.faction == nil or site.faction == 'Both' or site.faction == faction end
-- The faraway trainings due: {profession, newCap, rank, skill, cap, sites}. No capital of the faction teaches the rank.
function PT.TrainersDue(l)
    local out = {}
    local T = ns.TrainingErrands
    if not (T and T.RANK_TRAINERS and l) then return out end
    local level = tonumber(l.level) or 1
    for _, p in ipairs({'Alchemy', 'Blacksmithing', 'Enchanting', 'Engineering', 'Leatherworking', 'Tailoring'}) do
        local rank, cap = skillOf(l, p)
        local newCap = cap and NEXT[cap]
        local list = newCap and T.RANK_TRAINERS[p] and T.RANK_TRAINERS[p][newCap]
        local at = newCap and (EARLY_SKILL[p] and EARLY_SKILL[p][newCap] or cap)
        if list and not list.dungeon and rank >= at and level >= LEVEL[newCap] then
            local sites, capital = {}, false
            for _, site in ipairs(list) do
                if sides(site, l.faction) then
                    if CAPITAL[site.mapID] then capital = true end
                    if site.x and site.y then sites[#sites + 1] = site end
                end
            end
            if not capital and sites[1] then
                out[#out + 1] = {profession = p, newCap = newCap, rank = RANK_NAME[newCap], skill = rank, cap = cap, sites = sites}
            end
        end
    end
    return out
end
local function spot(site) return {mapID = site.mapID, x = site.x, y = site.y, name = site.name} end
local function yards(a, b)
    local p, q = P.World(a), P.World(b)
    if p and q and p[1] == q[1] then return ((p[2] - q[2]) ^ 2 + (p[3] - q[3]) ^ 2) ^ 0.5 end
end
local function seconds(from, to, s)
    local t = P.TravelSeconds and P.TravelSeconds(from, to, P.RunSpeed and P.RunSpeed(s) or 7, s.faction)
    if t then return t end
    local d = yards(from, to)
    return d and d / 7 or huge
end
local function nearest(sites, from, s)
    local best, bestT
    for _, site in ipairs(sites) do
        local t = seconds(from, spot(site), s)
        if not bestT or t < bestT then best, bestT = site, t end
    end
    return best
end
local function ringHubs(map)
    local all = factionOf(E.state) == 'Alliance' and ns.AllianceZoneRings or ns.ZoneRings
    local ring = type(all) == 'table' and all[map]
    return type(ring) == 'table' and ring.hubs or NONE
end
local function backHub(map, to)
    local best, bestD
    for _, h in ipairs(ringHubs(map)) do
        local at = R.HubSpot(h, map)
        local d = yards(at, to) or huge
        if not bestD or d < bestD then best, bestD = at, d end
    end
    return best
end
local function townName(site) return site.town or (P.ZoneName and P.ZoneName(spot(site))) or 'town' end

local function marks(trip)
    local d, now = db(), E.Time and E.Time() or 0
    local done, skipNow = {}, false
    -- Skip on the trip's card defers the card itself (GroupedSteps.lua's quest-route:proftrip:<key>). The card is a quest
    -- step, so in Completionist Main.lua keeps that deferral in E.CompletionistQuestDeferred instead (live-audit 24).
    for _, id in ipairs({trip.trainID, ID .. 'back', 'quest-route:proftrip:' .. trip.key}) do
        if type(d.manual) == 'table' and d.manual[id] then done[id], d.manual[id] = true, nil end
        for _, list in ipairs({d.deferred, E.CompletionistQuestDeferred}) do
            if type(list) == 'table' and list[id] then
                if list[id] > now then skipNow = true end
                list[id] = nil
            end
        end
    end
    return done, skipNow
end
local function finish(trip)
    local d = db()
    d.professionTrip = nil
    marks(trip)
end

-- QuestPlan's P.Apply, before planning: carries a trainer trip on, ends it, or starts one at a Hub. PT.trip = the trip.
function PT.Update(s)
    PT.trip = nil
    local d = db()
    if not (d and type(s) == 'table' and type(s.position) == 'table') then return end
    local l = live()
    local trip = d.professionTrip
    if type(trip) == 'table' then
        local done, skipNow = marks(trip)
        -- Done on the trip's card (Main.lua's P.Done saves the card's id, live-audit 26) ends it like Skip: not offered
        -- again until the next zone's Hub.
        if skipNow or done['quest-route:proftrip:' .. trip.key] then skip(trip.key, s) finish(trip) return end
        local _, cap = skillOf(l, trip.profession)
        if done[trip.trainID] or cap and cap >= trip.newCap then trip.trained = true end
        -- Trained on a trip that went there anyway (merged), or back at a Hub of the ring left: over.
        if trip.trained and (trip.merged or done[ID .. 'back'] or s.position.mapID == trip.map and hubOf(s)) then finish(trip) return end
        PT.trip = trip
        return
    end
    if R.holiday or not hubOf(s) or not l then return end
    for _, due in ipairs(PT.TrainersDue(l)) do
        local key = 'trainer:' .. due.profession .. ':' .. due.newCap
        local site = nearest(due.sites, s.position, s)
        if site and site.mapID ~= s.position.mapID and not skipped(key, s, nudged(due.profession, l)) then
            local back = backHub(s.position.mapID, spot(site))
            if back then
                trip = {key = key, profession = due.profession, newCap = due.newCap, rank = due.rank, map = s.position.mapID,
                    site = {name = site.name, mapID = site.mapID, x = site.x, y = site.y, town = townName(site)}, back = back,
                    trainID = 'gf-train:rank:' .. due.profession .. ':' .. due.newCap}
                d.professionTrip = trip
                PT.trip = trip
                return
            end
        end
    end
end

-- The trip's Plan line: "Plan: you're Alchemy 225 and level 35, so GF goes to Master Mycologist Shurome for Artisan
-- Alchemy now, with the other errands in Felwood."
function PT.TripLine(trip, s)
    local l = live()
    local rank = skillOf(l, trip.profession) or 0
    return format('Plan: you\'re %s %d and level %d, so GF goes to %s for %s %s now, with the other errands in %s.',
        trip.profession, rank, levelOf(s, l), trip.site.name, trip.rank, trip.profession, trip.site.town)
end
local function inTown(loc, site)
    if type(loc) ~= 'table' then return false end
    if CAPITAL[site.mapID] and loc.mapID == site.mapID then return true end
    local dd = yards(loc, spot(site))
    return dd ~= nil and dd <= TOWN_YARDS
end
local function trainRow(trip, s, tagged)
    local l = live()
    local rank, cap = skillOf(l, trip.profession)
    return {id = trip.trainID, kind = 'information', category = 'Crafting', questStep = false, planProfessionTrip = true,
        title = format('Train %s %s', trip.rank, trip.profession),
        detail = format('%s %s %s %d of %d', trip.site.name, DOT, trip.profession, rank or 0, cap or 0),
        body = format('Train %s %s at %s in %s.', trip.rank, trip.profession, trip.site.name, trip.site.town),
        destination = spot(trip.site), profession = trip.profession, _profTrip = tagged and trip.key or nil}
end
-- The trip's rows: train (until trained), back to the Hub.
function PT.Rows(s)
    local trip = PT.trip
    if not trip then return {} end
    local out = {}
    if not trip.trained then out[1] = trainRow(trip, s, true) end
    out[#out + 1] = {id = ID .. 'back', kind = 'information', category = 'Questing', questStep = false, planProfessionTrip = true,
        title = 'Back to ' .. trip.back.name, body = format('Back to %s; the ring carries on from there.', trip.back.name),
        destination = trip.back, _profTrip = trip.key}
    return out
end

-- ---------------------------------------------------------------- specialization choice rows
local function chosen(id)
    local d = db()
    if type(d) == 'table' and type(d.manual) == 'table' and d.manual[id] then d.manual[id] = nil return true end
end
local function deferredNow(id)
    local d = db()
    local t = type(d) == 'table' and type(d.deferred) == 'table' and d.deferred[id]
    if t then d.deferred[id] = nil end
    return t and E.Time and t > E.Time()
end
-- The choice rows for every group the character is eligible for and hasn't picked (or skipped at this Hub).
function PT.ChoiceRows(s)
    local rows = {}
    local l = live()
    if not (l and type(s) == 'table') then return rows end
    local level = levelOf(s, l)
    for _, ch in ipairs(CHOICES) do
        local rank = skillOf(l, ch.profession)
        local ok = rank and rank >= ch.skill and level >= ch.level and (not ch.after or PT.Picked(ch.profession, s) == ch.after)
        if ok then
            for _, o in ipairs(ch.options) do
                local id = SPEC_ID .. ch.group .. ':' .. o.name
                if chosen(id) then PT.Pick(ch.group, o.name) end
                if deferredNow(id) then skip('spec:' .. ch.group, s) end
            end
        end
        if ok and not PT.Picked(ch.group, s) and not skipped('spec:' .. ch.group, s, true) then
            local heading = format('%s %d, level %d: your choice', ch.profession, rank, level)
            for _, o in ipairs(ch.options) do
                rows[#rows + 1] = {id = SPEC_ID .. ch.group .. ':' .. o.name, kind = 'information', category = 'Crafting',
                    questStep = false, specChoice = o.name, specGroup = ch.group, specHeading = heading, specNote = ch.note,
                    title = format('%s specialization: %s', ch.group, o.name),
                    detail = heading .. ' ' .. DOT .. ' ' .. concat(o.facts, ' '),
                    body = format('%s specialization: %s %s Select it and press Pick to choose it; Skip asks again at the next Hub.',
                        ch.profession, concat(o.facts, ' '), ch.note)}
            end
        end
    end
    return rows
end

-- ---------------------------------------------------------------- Annora (Critical quest treatment)
local function annoraDue(l)
    local T = ns.TrainingErrands
    for _, d in ipairs(T and l and T.Due(l) or NONE) do
        if d.how == 'dungeon' and d.profession == 'Enchanting' and d.newCap == 300 then return d end
    end
end
-- Inside Uldaman with Artisan Enchanting due: "Train Artisan Enchanting" with Annora, a step of the run.
function PT.InsideRows(here)
    if not (type(here) == 'table' and here.Uldaman) then return {} end
    local d = annoraDue(live())
    if not d then return {} end
    return {{id = ID .. 'annora', kind = 'information', category = 'Crafting', questStep = false, insideStep = 'Uldaman',
        title = 'Train Artisan Enchanting', detail = 'Annora ' .. DOT .. ' shows up once her room is cleared',
        body = 'Annora teaches Artisan Enchanting and the recipes from 230 up. She shows up once every mob in her room is dead.',
        profession = 'Enchanting'}}
end
-- Skip on Annora's line in the Professions section (ticket 12): put away until the next Hub, like a training errand.
function PT.SkipAnnora(s) skip('annora', s) end
function PT.AnnoraSkipped(s) return skipped('annora', s or E.state, true) end
-- Uldaman's dungeon trip: "Plan: Annora is in this run: train Artisan Enchanting with her."
function PT.DungeonLine(name)
    if name ~= 'Uldaman' or not annoraDue(live()) or PT.AnnoraSkipped() then return nil end
    return 'Plan: Annora is in this run: train Artisan Enchanting with her.'
end

-- ---------------------------------------------------------------- into the step list
local function isMine(row)
    return type(row) == 'table' and type(row.id) == 'string'
        and (row.id:sub(1, #ID) == ID or row.id:sub(1, #SPEC_ID) == SPEC_ID or row.planProfessionTrip == true)
end
-- QuestPlan's P.Apply, after GatheringTrips.Insert: the trip's rows just before a Gathering trip's (or the ring's own),
-- after the trips that go first; a trip that already goes to the trainer's town (a Class or dungeon trip) takes the
-- training there instead. Pickups and hand-ins in the trainer's town join the trip. The choice rows follow.
function PT.Insert(out, plan, s, at)
    for i = #out, 1, -1 do
        if isMine(out[i]) then
            table.remove(out, i)
            if at and i < at then at = at - 1 end
        elseif type(out[i]) == 'table' then
            out[i]._profTrip = nil   -- an errand of an earlier pass (rows can come back through here)
        end
    end
    local trip = PT.trip
    if trip then trip.merged = nil end
    local present = {}
    for _, row in ipairs(out) do if type(row) == 'table' and row.id then present[row.id] = true end end
    if trip and not trip.trained and not present[trip.trainID] then
        -- A trip going to that town anyway (not the ring under way): the training rides on it.
        for bi, b in ipairs(plan and plan.blocks or NONE) do
            if not b.ringHub and (b.classTrip or b.critical) then
                local last
                for _, st in ipairs(b.route or NONE) do if inTown(st.loc or st.row.destination, trip.site) then last = st.row end end
                if last then
                    for i, row in ipairs(out) do
                        if row == last then
                            table.insert(out, i + 1, trainRow(trip, s, false))
                            trip.merged = true
                            return PT.InsertChoices(out, at, s)
                        end
                    end
                end
            end
        end
    end
    trip = trip and not trip.merged and trip or nil
    local rows = trip and PT.Rows(s) or {}
    if trip and present[trip.trainID] and rows[1] and rows[1].id == trip.trainID then table.remove(rows, 1) end
    if rows[1] then
        -- Pickups and hand-ins in the trainer's town, off the ring under way: the trip's errands there.
        local first = plan and plan.blocks and plan.blocks[1]
        local ringRows = {}
        for _, b in ipairs(plan and plan.blocks or NONE) do
            if b.ringHub and b.mapID == trip.map then for _, st in ipairs(b.route or NONE) do ringRows[st.row] = true end end
        end
        local errands = {}
        if not trip.trained then
            for i = #out, 1, -1 do
                local row = out[i]
                if type(row) == 'table' and (row.kind == 'accept' or row.kind == 'turnin') and not ringRows[row]
                    and not row._holiday and inTown(row.destination, trip.site) then
                    table.insert(errands, 1, table.remove(out, i))
                    if at and i < at then at = at - 1 end
                end
            end
            for k, row in ipairs(errands) do row._profTrip = trip.key table.insert(rows, 1 + k, row) end
        end
        local pos
        for i, row in ipairs(out) do
            if type(row) == 'table' and type(row.id) == 'string' and row.id:find('^gf%-plan:gathering:') and not pos then pos = i end
        end
        -- A Gathering trip now waits behind the ring's quests (live-audit 27), so the ring's own rows can come first:
        -- before whichever of the two leads.
        if first then
            local ring
            for _, b in ipairs(plan.blocks) do if b.ringHub then ring = b break end end
            if ring then
                local mine = {}
                for _, st in ipairs(ring.route or NONE) do mine[st.row] = true end
                for i, row in ipairs(out) do if mine[row] then pos = math.min(pos or i, i) break end end
            end
        end
        if not pos then
            pos = at or 1
            local lead = first and not first.ringHub and first.quests or NONE
            for i, row in ipairs(out) do
                if type(row) == 'table' and (row._holiday or row.quest and lead[row.quest]) then pos = i + 1 end
            end
        end
        for k, row in ipairs(rows) do table.insert(out, pos + k - 1, row) end
    end
    return PT.InsertChoices(out, at, s)
end
function PT.InsertChoices(out, at, s)
    local rows = PT.ChoiceRows(s)
    local pos = math.min(at or 1, #out + 1)
    for k, row in ipairs(rows) do table.insert(out, pos + k - 1, row) end
end

-- The cards (GroupedSteps.lua): the trainer trip under way, and each specialization choice.
function PT.Card(s)
    local trip = PT.trip
    if not trip or trip.merged then return nil end
    return {key = trip.key, title = 'Profession trip', heading = 'Profession trip ' .. DOT .. ' ' .. trip.site.town,
        progress = not trip.trained and PT.TripLine(trip, s or E.state) or nil}
end
