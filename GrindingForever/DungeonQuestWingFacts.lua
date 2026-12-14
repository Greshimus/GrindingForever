local _, ns = ...

-- Positive, quest-specific wing facts. A missing quest is deliberately unknown.
-- Membership describes the required dungeon visit, or a proven breadcrumb / reward
-- stage of that visit. It does not restrict the full quest chain or player state.
-- Objective hints contain only targets local to the named wing, not outdoor work
-- or ordinary materials that may be obtained anywhere.
-- Primary evidence: QuestieDB Forever v1.1.2, commit
-- e1652ce62113c152da682baf2d6fb85f1396bcfb (quest text, links, item sources),
-- checked against the current curated DungeonReference encounters and quests.
local Q = "QuestieDB Forever v1.1.2; curated DungeonReference wing targets"
local L = "QuestieDB Forever v1.1.2; Athenaeum reached through North or West"
local B = "https://polestar.guide/guides/class/rogue/the-eye-of-bhossca (2026-11-15)"

ns.DungeonQuestWingFacts = {
    ["scarlet monastery"] = { quests = {
        [1048] = {wings={"library","armory","cathedral"}, objectives={["npc:3974"]={"library"},["npc:3975"]={"armory"},["npc:3976"]={"cathedral"},["npc:3977"]={"cathedral"}}, source=Q},
        [1049] = {wings={"library"}, objectives={["item:5535"]={"library"}}, source=Q},
        [1050] = {wings={"library"}, objectives={["item:5536"]={"library"}}, source=Q},
        [1051] = {wings={"graveyard"}, objectives={["npc:3981"]={"graveyard"}}, source=Q.."; Vorrel pickup / return, ring recovered outdoors"},
        [1053] = {wings={"library","armory","cathedral"}, objectives={["npc:3974"]={"library"},["npc:3975"]={"armory"},["npc:3976"]={"cathedral"},["npc:3977"]={"cathedral"}}, source=Q},
        [1113] = {wings={"graveyard","library","armory","cathedral"}, objectives={["item:5805"]={"graveyard","library","armory","cathedral"}}, source=Q.."; Heart of Zeal drops include Vishas, Loksey, Herod, Mograine and Whitemane"},
        [1160] = {wings={"library"}, objectives={["item:5861"]={"library"}}, source=Q.."; quest text names the Library"},
        [1394] = {wings={"library"}, objectives={}, source=Q.."; outdoor followup of 1160 through 6628"},
        [6141] = {wings={"library","armory","cathedral"}, objectives={}, source=Q.."; outdoor breadcrumb to 1053 through 261 and 1052"},
        [78676] = {wings={"graveyard","library"}, objectives={["item:210953"]={"library"}}, source=B.."; solo assignment visits both wings"},
        [78699] = {wings={"graveyard","library"}, objectives={}, source=B.."; reward stage of 78676, not a second dungeon objective"},
        [96800] = {wings={"library"}, objectives={["item:273169"]={"library"},["object:650929"]={"library"}}, source=Q.."; Doan's borrowed Runemasters book"},
    }},
    ["dire maul"] = { quests = {
        [1193] = {wings={"north"}, objectives={["object:179485"]={"north"}}, source=Q.."; Slip'kik's broken trap"},
        [1318] = {wings={"north","west"}, objectives={["npc:14325"]={"north"},["npc:11486"]={"west"},["item:18336"]={"west"}}, source=Q.."; Captain Kromcrush requests Prince Tortheldrin's gauntlet"},
        [5518] = {wings={"north"}, objectives={["npc:14338"]={"north"},["item:18240"]={"north"}}, source=Q},
        [5519] = {wings={"north"}, objectives={["npc:14338"]={"north"},["item:18240"]={"north"}}, source=Q.."; repeat of 5518"},
        [5525] = {wings={"north"}, objectives={["npc:14338"]={"north"},["item:18250"]={"north"}}, source=Q},
        [5526] = {wings={"east"}, objectives={["npc:11492"]={"east"},["item:18540"]={"east"}}, source=Q.."; Felvine at Alzzin"},
        [5528] = {wings={"north"}, objectives={["npc:14322"]={"north"}}, source=Q},
        [7429] = {wings={"north"}, objectives={["npc:14338"]={"north"},["item:18250"]={"north"}}, source=Q.."; repeat of 5525"},
        [7441] = {wings={"east"}, objectives={["npc:14354"]={"east"},["item:18261"]={"east"}}, source=Q.."; Pusillin's book"},
        [7461] = {wings={"west"}, objectives={["npc:11496"]={"west"},["npc:11486"]={"west"}}, source=Q},
        [7462] = {wings={"west"}, objectives={["object:179517"]={"west"}}, source=Q.."; treasure followup of 7461"},
        [7463] = {wings={"east"}, objectives={["npc:13280"]={"east"},["item:18299"]={"east"}}, source=Q.."; Hydrospawn objective, Athenaeum questgiver does not relocate it"},
        [7481] = {wings={"north","west"}, objectives={["object:179544"]={"north","west"}}, source=L.."; Telmius Dreamseeker's remains"},
        [7482] = {wings={"north","west"}, objectives={["object:179544"]={"north","west"}}, source=L.."; Telmius Dreamseeker's remains"},
        [7483] = {wings={"north","west"}, objectives={["npc:14368"]={"north","west"}}, source=L.."; Libram turn-in, other materials have external sources"},
        [7484] = {wings={"north","west"}, objectives={["npc:14368"]={"north","west"}}, source=L.."; Libram turn-in, other materials have external sources"},
        [7485] = {wings={"north","west"}, objectives={["npc:14368"]={"north","west"}}, source=L.."; Libram turn-in, other materials have external sources"},
        [7488] = {wings={"east"}, objectives={["npc:14327"]={"east"},["item:18426"]={"east"}}, source=Q},
        [7489] = {wings={"east"}, objectives={["npc:14327"]={"east"},["item:18426"]={"east"}}, source=Q},
        [7492] = {wings={"east"}, objectives={}, source=Q.."; outdoor breadcrumb to 7489"},
        [7494] = {wings={"east"}, objectives={}, source=Q.."; outdoor breadcrumb to 7488"},
        [7498] = {wings={"north","west"}, objectives={["npc:14383"]={"north","west"}}, source=L.."; Rogue book turn-in"},
        [7499] = {wings={"north","west"}, objectives={["npc:14383"]={"north","west"}}, source=L.."; Warrior book turn-in"},
        [7500] = {wings={"north","west"}, objectives={["npc:14383"]={"north","west"}}, source=L.."; Mage book turn-in"},
        [7501] = {wings={"north","west"}, objectives={["npc:14382"]={"north","west"}}, source=L.."; Paladin book turn-in"},
        [7502] = {wings={"north","west"}, objectives={["npc:14382"]={"north","west"}}, source=L.."; Warlock book turn-in"},
        [7503] = {wings={"north","west"}, objectives={["npc:14382"]={"north","west"}}, source=L.."; Hunter book turn-in"},
        [7504] = {wings={"north","west"}, objectives={["npc:14381"]={"north","west"}}, source=L.."; Priest book turn-in"},
        [7505] = {wings={"north","west"}, objectives={["npc:14381"]={"north","west"}}, source=L.."; Shaman book turn-in"},
        [7506] = {wings={"north","west"}, objectives={["npc:14381"]={"north","west"}}, source=L.."; Druid book turn-in"},
        [7507] = {wings={"north","west"}, objectives={["npc:14368"]={"north","west"}}, source=L.."; Foror / Nostro compendium turn-in"},
        [7508] = {wings={"north","west"}, objectives={["npc:14368"]={"north","west"}}, source=L.."; return the Dull and Flat Elven Blade; next stage leaves Dire Maul"},
        [7631] = {wings={"west"}, objectives={["npc:14502"]={"west"}}, source=Q.."; Xorothian ritual at Immol'thar's prison"},
        [7643] = {wings={"west"}, objectives={["npc:11489"]={"west"},["npc:14566"]={"west"}}, source=Q.."; free Ancient Equine Spirit by defeating Tendris Warpwood"},
        [7703] = {wings={"north","west"}, objectives={["npc:14325"]={"north"},["npc:11486"]={"west"},["item:18336"]={"west"}}, source=Q.."; Captain Kromcrush requests Prince Tortheldrin's gauntlet"},
        [7877] = {wings={"west"}, objectives={["object:179517"]={"west"}}, source=Q.."; treasure followup of 7461"},
        [8948] = {wings={"north","west"}, objectives={["npc:16032"]={"north","west"}}, source=L.."; Falrin Treeshaper introduction"},
        [8949] = {wings={"north"}, objectives={["item:21982"]={"north"}}, source=Q.."; Ogre Warbeads also obtainable in Lower Blackrock Spire"},
        [8950] = {wings={"west"}, objectives={["item:22224"]={"west"}}, source=Q.."; Jeering Spectre essence from West ghosts"},
        [8967] = {wings={"east"}, objectives={["npc:16097"]={"east"}}, source=Q.."; Isalien at Alzzin's shrine"},
        [8990] = {wings={"east"}, objectives={["npc:16097"]={"east"}}, source=Q.."; Isalien at Alzzin's shrine"},
        -- 5247 and 5250 intentionally absent: Questie records the Dire Pool
        -- (178224 / item 16973) outdoors in Feralas, not in a Dire Maul wing.
    }},
    ["stratholme"] = { quests = {
        [5122] = {wings={"living"}, objectives={["item:12845"]={"living"}}, source=Q.."; Scarlet Bastion medallion"},
        [5125] = {wings={"undead"}, objectives={["npc:10440"]={"undead"}}, source=Q.."; Aurius and Baron encounter"},
        [5212] = {wings={"living","undead"}, objectives={["item:13174"]={"living","undead"}}, source=Q.."; Plagued Flesh sources include Timmy (10808) and Baron (10440)"},
        [5213] = {wings={"undead"}, objectives={["item:13176"]={"undead"}}, source=Q.."; ziggurat data"},
        [5214] = {wings={"living"}, objectives={["npc:11058"]={"living"},["item:13172"]={"living"}}, source=Q},
        [5243] = {wings={"living","undead"}, objectives={["item:13180"]={"living","undead"}}, source=Q.."; Holy Water supply crates across both routes"},
        [5251] = {wings={"living"}, objectives={["npc:10811"]={"living"},["object:176245"]={"living"}}, source=Q},
        [5262] = {wings={"living"}, objectives={["npc:10813"]={"living"},["item:13250"]={"living"}}, source=Q},
        [5263] = {wings={"undead"}, objectives={["npc:10440"]={"undead"},["item:13251"]={"undead"}}, source=Q},
        [5281] = {wings={"living","undead"}, objectives={}, source=Q.."; outdoor breadcrumb to 5282"},
        [5282] = {wings={"living","undead"}, objectives={["npc:11122"]={"living","undead"}}, source=Q.."; Restless Souls in the shared streets"},
        [5463] = {wings={"undead"}, objectives={["object:176631"]={"undead"}}, source=Q.."; Baron room ritual"},
        [5848] = {wings={"living"}, objectives={["item:14679"]={"living"}}, source=Q.."; Scarlet Bastion painting"},
        [5961] = {wings={"undead"}, objectives={}, source=Q.."; Nathanos breadcrumb leading to Ramstein 6163"},
        [6163] = {wings={"undead"}, objectives={["npc:10439"]={"undead"},["item:15880"]={"undead"}}, source=Q},
        [8945] = {wings={"undead"}, objectives={["npc:16031"]={"undead"}}, source=Q.."; Ysida rescue"},
        [8968] = {wings={"living"}, objectives={["npc:16101"]={"living"},["npc:16102"]={"living"}}, source=Q.."; Jarien and Sothos in Balnazzar's room"},
        [8991] = {wings={"living"}, objectives={["npc:16101"]={"living"},["npc:16102"]={"living"}}, source=Q.."; Jarien and Sothos in Balnazzar's room"},
    }},
    ["blackrock spire"] = { quests = {
        [4701] = {wings={"lower"}, objectives={["npc:10220"]={"lower"}}, source=Q},
        [4724] = {wings={"lower"}, objectives={["npc:10220"]={"lower"}}, source=Q},
        [4729] = {wings={"lower"}, objectives={["item:12263"]={"lower"}}, source=Q.."; Worg Pup"},
        [4734] = {wings={"upper"}, objectives={["object:175124"]={"upper"}}, source=Q.."; Rookery egg"},
        [4735] = {wings={"upper"}, objectives={["item:12241"]={"upper"}}, source=Q.."; Rookery egg collection"},
        [4742] = {wings={"lower"}, objectives={["npc:10299"]={"lower"},["npc:9196"]={"lower"},["npc:9237"]={"lower"},["npc:9568"]={"lower"},["item:12336"]={"lower"},["item:12335"]={"lower"},["item:12337"]={"lower"},["item:12219"]={"lower"}}, source=Q.."; Vaelan and the three gem bosses"},
        [4743] = {wings={"lower"}, objectives={["npc:10299"]={"lower"}}, source=Q.."; Vaelan pickup / return; forging is outdoors at Emberstrife"},
        [4764] = {wings={"upper"}, objectives={["item:12352"]={"upper"}}, source=Q.."; Doomrigger's Clasp"},
        [4765] = {wings={"upper"}, objectives={}, source=Q.."; outdoor delivery followup of 4764"},
        [4766] = {wings={"upper"}, objectives={}, source=Q.."; outdoor breadcrumb to 4764"},
        [4768] = {wings={"upper"}, objectives={["item:12358"]={"upper"}}, source=Q.."; Darkstone Tablet at the Rookery"},
        [4769] = {wings={"upper"}, objectives={}, source=Q.."; outdoor breadcrumb to 4768"},
        [4788] = {wings={"lower"}, objectives={["item:12740"]={"lower"},["item:12741"]={"lower"}}, source=Q.."; fifth and sixth Mosh'aru tablets"},
        [4862] = {wings={"lower"}, objectives={["item:12530"]={"lower"}}, source=Q.."; Spire Spider Egg"},
        [4866] = {wings={"lower"}, objectives={["npc:10596"]={"lower"}}, source=Q.."; Mother Smolderweb debuff; Ragged John turn-in is outdoors"},
        [4867] = {wings={"lower"}, objectives={["npc:10584"]={"lower"},["item:12712"]={"lower"}}, source=Q.."; Urok Doomhowl"},
        [4903] = {wings={"lower"}, objectives={["npc:9568"]={"lower"},["npc:9196"]={"lower"},["npc:9237"]={"lower"},["item:12562"]={"lower"}}, source=Q},
        [4907] = {wings={"upper"}, objectives={}, source=Q.."; Tinkee breadcrumb to Rookery egg chain"},
        [4974] = {wings={"upper"}, objectives={["npc:10429"]={"upper"},["item:12630"]={"upper"}}, source=Q.."; Rend Blackhand"},
        [4981] = {wings={"lower"}, objectives={["npc:10257"]={"lower"}}, source=Q.."; find Bijou"},
        [4982] = {wings={"lower"}, objectives={["item:12345"]={"lower"}}, source=Q},
        [4983] = {wings={"lower"}, objectives={["npc:10257"]={"lower"}}, source=Q.."; report from Bijou, outdoor delivery"},
        [5001] = {wings={"lower"}, objectives={["item:12345"]={"lower"}}, source=Q},
        [5002] = {wings={"lower"}, objectives={["npc:10257"]={"lower"}}, source=Q.."; message from Bijou, outdoor delivery"},
        [5047] = {wings={"upper"}, objectives={["npc:10776"]={"upper"}}, source=Q.."; Finkle after The Beast"},
        [5081] = {wings={"lower"}, objectives={["npc:9237"]={"lower"},["npc:9196"]={"lower"},["npc:9568"]={"lower"}}, source=Q},
        [5089] = {wings={"lower"}, objectives={["npc:9568"]={"lower"},["item:12780"]={"lower"}}, source=Q.."; Wyrmthalak's command, next quest 5102 is Upper"},
        [5102] = {wings={"upper"}, objectives={["npc:10363"]={"upper"}}, source=Q},
        [5127] = {wings={"upper"}, objectives={["npc:10899"]={"upper"}}, source=Q.."; Goraluk Anvilcrack's forge"},
        [5160] = {wings={"upper"}, objectives={["npc:10740"]={"upper"}}, source=Q.."; Awbee pickup, outdoor delivery"},
        [6502] = {wings={"upper"}, objectives={["npc:10363"]={"upper"},["item:16663"]={"upper"}}, source=Q},
        [6569] = {wings={"lower","upper"}, objectives={["item:16786"]={"lower","upper"}}, source=Q.."; Black Dragonspawn Eye sources include Wyrmthalak (9568) and Solakar (10264)"},
        [6602] = {wings={"upper"}, objectives={["npc:10363"]={"upper"},["item:16663"]={"upper"}}, source=Q},
        [7761] = {wings={"upper"}, objectives={["npc:10363"]={"upper"},["object:179880"]={"upper"}}, source=Q.."; Drakkisath guards the brand"},
        [8949] = {wings={"lower"}, objectives={["item:21982"]={"lower"}}, source=Q.."; explicit Blackrock Spire alternative to Dire Maul ogres, sources include Omokk"},
        [8966] = {wings={"lower"}, objectives={["npc:16080"]={"lower"}}, source=Q.."; Mor Grayhoof at Voone's room"},
        [8989] = {wings={"lower"}, objectives={["npc:16080"]={"lower"}}, source=Q.."; Mor Grayhoof at Voone's room"},
        [8995] = {wings={"upper"}, objectives={["npc:16042"]={"upper"}}, source=Q.."; Lord Valthalak at The Beast's room"},
    }},
}

-- Dungeon work of a chain whose giver stands outside (Bodley in Blackrock Mountain, ticket zone-rings 30, ADR 0008):
-- each quest joins that dungeon's quests, so it is in Prepare's fetch, on the run and in the Dungeons tab like any
-- quest of the dungeon. run = the run's line for it. check = "Checked" when GF's data above says where, "Unchecked"
-- when the place is written by hand from game knowledge (the owner confirms it; until then the line says so, as How
-- lines do). inside = picked up inside the dungeon (never fetched). A quest joined to a dungeon does not drag its
-- earlier steps into that dungeon's series: Components of Importance stay open-world work on their rings.
local OWNER = "Owner's ruling, zone-rings 30 Q3 (2026-12-14): written by hand from game knowledge"
local BRAZIER = " with the Brazier of Beckoning"
ns.DungeonRunQuests = {
    {quest=8966, dungeon="Lower Blackrock Spire", run="Summon Mor Grayhoof"..BRAZIER, check="Checked", source=Q},
    {quest=8989, dungeon="Lower Blackrock Spire", run="Summon Mor Grayhoof"..BRAZIER, check="Checked", source=Q},
    {quest=8967, dungeon="Dire Maul: East", run="Summon Isalien"..BRAZIER, check="Checked", source=Q},
    {quest=8990, dungeon="Dire Maul: East", run="Summon Isalien"..BRAZIER, check="Checked", source=Q},
    {quest=8968, dungeon="Stratholme: Living", run="Summon Jarien and Sothos"..BRAZIER, check="Checked", source=Q},
    {quest=8991, dungeon="Stratholme: Living", run="Summon Jarien and Sothos"..BRAZIER, check="Checked", source=Q},
    {quest=8969, dungeon="Scholomance", run="Summon Kormok"..BRAZIER, check="Unchecked", source=OWNER.."; the quest's own map is Scholomance's"},
    {quest=8992, dungeon="Scholomance", run="Summon Kormok"..BRAZIER, check="Unchecked", source=OWNER.."; the quest's own map is Scholomance's"},
    {quest=8995, dungeon="Upper Blackrock Spire", run="Summon Lord Valthalak"..BRAZIER, check="Checked", source=Q},
    {quest=8994, dungeon="Lower Blackrock Spire", run="Collect 40 Blackrock Bracers from Blackrock Spire's orcs", check="Unchecked", source=OWNER},
    {quest=8994, dungeon="Upper Blackrock Spire", run="Collect 40 Blackrock Bracers from the Blackhand orcs", check="Unchecked", source=OWNER},
    {quest=8961, dungeon="Blackrock Depths", run="Take the Incendicite of Incendius from Lord Incendius", check="Unchecked", source=OWNER},
    {quest=8961, dungeon="Upper Blackrock Spire", run="Take the Ember of Emberseer from Pyroguard Emberseer", check="Unchecked", source=OWNER},
    {quest=8996, dungeon="Upper Blackrock Spire", run="Pick up Return to Bodley after Mea Culpa", check="Unchecked", source=OWNER, inside=true},
}

-- The run's line for a quest in a dungeon, marked "(unchecked)" until the owner confirms its place; nil when none.
function ns.DungeonRunLine(questID, dungeon)
    for _, f in ipairs(ns.DungeonRunQuests) do
        if f.quest == questID and (not dungeon or f.dungeon == dungeon) then
            return f.check == "Unchecked" and (f.run .. " (unchecked)") or f.run, f
        end
    end
end

-- Each joined quest goes into its dungeon's reference quests (read by Prepare Quests, the Dungeons tab and the planner).
do
    local reference, data = ns.DungeonReference or {}, ns.ForeverQuestData
    for _, f in ipairs(ns.DungeonRunQuests) do
        local d, q = reference[f.dungeon], data and data.quests and data.quests[f.quest]
        if type(d) == "table" and q then
            d.quests = d.quests or {}
            local have = false
            for _, ref in ipairs(d.quests) do if ref.id == f.quest then have = true end end
            if not have then
                local side = tonumber(q.side)
                table.insert(d.quests, {id=f.quest, name=q.title, faction=side == 1 and "Alliance" or side == 2 and "Horde" or "Both",
                    min_level=q.min_level, startsInDungeon=f.inside or nil, joined=true, run=f.run, check=f.check})
            end
        end
    end
end
