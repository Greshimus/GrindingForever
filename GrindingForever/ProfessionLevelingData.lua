local _, ns = ...

-- Spell IDs in rank order, with alternatives for material and recipe availability.
-- Brackets express preferences. Live skill, cap, recipe color, and reagent counts
-- determine whether a recipe can actually advance the character.
-- Recipe IDs and ranges checked against Forever SkillLineAbility and SpellReagents.
-- Book vendors and quest trainers use the bundled Forever catalog and quest records.
-- Each bracket is {upTo, spellID...}: its recipes serve while skill < upTo, from the
-- previous bracket's upTo (skill 1 for the first). Every path is swept from skill 1
-- by E:\GF\private\tools\profession_path_facts.py: at each skill some default,
-- trainer, vendor or quest recipe in the bracket gives a skill-up (Mining's smelting
-- has none from 140 to 154; mining nodes level it there). How each recipe is learned
-- is in ProfessionPathFacts.lua.
ns.ProfessionLevelingData = {
    Crafts = {
        Alchemy = {
            {15, 1245246, 1245250, 7183}, -- default recipes; Elixir of Minor Defense is orange to 55
            {55, 2329, 3170, 7183},
            {80, 2331, 2334},
            {120, 3171, 7179, 2334},
            {145, 3173, 7837},
            {165, 3177, 7845},
            {185, 3452, 3448},
            {205, 3450, 3448},
            {220, 11448, 11451},
            {240, 11448, 12609, 11460},
            {265, 11467, 11478},
            {285, 11478, 17554, 17555},
            {300, 17571, 17573, 17557, 17580, 1231583}, -- Major Discolored Healing Potion: trainer, 285-294
        },
        Blacksmithing = {
            {10, 1245287, 2660, 3115},
            {25, 2660, 3115, 2662},
            {50, 3320, 2662},
            {70, 3326, 2661},
            {85, 2666, 7818},
            {100, 3328, 2670},
            {125, 3337, 2674, 3117},
            {140, 8768, 14379, 9985},
            {150, 3501, 3506},
            {160, 3501, 3506, 1252283}, -- Green Iron Bracers, Leggings, or Hard Gold Boots
            {165, 3501, 7223, 3506, 1252283},
            {175, 7223, 3501, 1252283}, -- Golden Scale Bracers, including an iron-only fallback
            {185, 9918, 9921, 9920, 7223},
            {205, 9928, 9931, 7223},
            {225, 9931, 9959, 9964},
            {235, 16640, 16641, 16639},
            {250, 16643, 16644, 9964, 9968, 10001}, -- Thorium plans drop in Forever; Heavy Mithril Boots, Big Black Mace train
            {275, 16643, 16644, 16649},
            {285, 16649, 16652, 16653},
            {300, 16662, 16657, 16658, 16725},
        },
        Enchanting = {
            {15, 7421, 1245320, 1245321, 25124},
            {70, 7420, 7418, 14293},
            {100, 7426, 7457, 7454},
            {130, 7771, 7745, 13378},
            {155, 7857, 13501},
            {170, 13607, 13529},
            {185, 13642, 13622, 13637},
            {205, 13661, 13663},
            {225, 13693, 13746, 13815},
            {245, 13822, 13815},
            {265, 13935, 13917, 13945, 13948},
            {285, 13948, 20017, 20020},
            {300, 20015, 20012, 20023},
        },
        Engineering = {
            {30, 3918},
            {50, 3922, 3923},
            {75, 3923, 3977},
            {90, 3929, 3930, 3977},
            {110, 3973, 3938, 8334},
            {135, 3945, 3947, 3978},
            {150, 6458, 3950},
            {175, 12584, 6458, 9271},
            {195, 12585, 12586, 3962},
            {215, 3962, 12591, 12590},
            {235, 12594, 12595, 12591},
            {250, 12618, 12619},
            {260, 19788, 23070},
            {275, 19791, 23070},
            {285, 19795, 19791},
            {300, 19800, 19815, 19795},
        },
        Leatherworking = {
            {30, 2152, 2881},
            {55, 3816, 3756, 9060},
            {75, 3756, 2161},
            {90, 3817, 20648, 2165},
            {120, 2167, 2168, 9074},
            {145, 3818, 3766, 20649},
            {165, 3774, 7151},
            {185, 7156, 10487, 7151},
            {205, 10507, 10499, 10487},
            {225, 10511, 10548, 10507},
            {250, 19047, 19058, 10558},
            -- Forever made the Wicked/Runic patterns below drops; the sold Wicked Leather Gauntlets
            -- (Werg Thickblade / Leonard Porter) and Runic Leather Headband (Jase Farlane) fill 250-299.
            {265, 19052, 19055, 19049},
            {280, 19052, 19071, 19049, 19082},
            {300, 19071, 19083, 19102, 19082},
        },
        Tailoring = {
            {30, 2963, 2387},
            {55, 8776, 2385},
            {75, 2964, 2402},
            {100, 2402, 3848, 3843},
            {120, 3839, 3848},
            {150, 8762, 8764, 8760},
            {175, 3861, 8764},
            {195, 12050, 12053, 12061},
            {215, 12072, 12074, 18401},
            {245, 18402, 12074},
            {260, 18402, 18403, 18406},
            {275, 18415, 18423, 18421, 18438},
            {285, 18450, 18423, 18444, 1257487}, -- Runecloth Cuffs: Pexmit (Mount Hyjal) sells it
            {300, 18450, 18444, 18452, 24902, 1257487, 18560}, -- Mooncloth (Qia, Winterspring) covers 295-299
        },
        Cooking = {
            {45, 7751, 7752, 15935, 2539},
            {75, 2795, 6413, 2540},
            {100, 7753, 7827, 2541},
            {130, 2546, 3370, 25704},
            {150, 7755, 6418, 2547},
            {175, 3376, 6500, 15853, 3398},
            {215, 20916, 4094, 7213, 7828},
            {240, 21175, 15906, 15910},
            {265, 18238, 18241, 18239},
            {290, 18244, 18243, 18240},
            {300, 18245, 18247, 18246},
        },
        ['First Aid'] = {
            {40, 3275},
            {80, 3276},
            {115, 3277, 7934},
            {150, 3278, 7935},
            {180, 7928, 1259343},
            {210, 7929, 7928},
            {240, 10840, 1259341},
            {260, 10841},
            {290, 18629},
            {300, 18630, 1259345},
        },
        Mining = {
            {65, 2657},
            {125, 2658, 2659, 3304},
            {140, 3307},
            {185, 3308},
            -- Mine nodes when known smelting recipes offer no skill-up chance.
        },
    },
    -- Reagent targets for the current skill band. Source-specific thresholds
    -- and the character's route decide whether a target can be suggested here.
    Gathering = {
        Herbalism = {
            {1, 2447, 765}, {15, 2449}, {50, 785}, {70, 2450},
            {85, 3820}, {100, 2453}, {115, 3355}, {120, 3369},
            {125, 3356}, {150, 3357}, {160, 3818}, {170, 3821},
            {185, 3358}, {195, 3819}, {205, 4625}, {210, 8831},
            {220, 8836}, {230, 8838}, {235, 8839}, {245, 8845},
            {250, 8846}, {260, 13464}, {270, 13463}, {280, 13465},
            {285, 13466}, {290, 13467},
        },
        Mining = {
            {1, 2770}, {65, 2771}, {75, 2775}, {125, 2772},
            {155, 2776}, {175, 3858}, {230, 7911, 11370}, {245, 10620},
        },
        Skinning = {
            {1, 2934, 2318}, {100, 2319, 2318}, {150, 4234, 2319},
            {200, 4304, 4234}, {250, 8170, 4304},
        },
        Fishing = {
            {1, 6291, 6303}, {50, 6289, 6361}, {100, 6308, 21071},
            {150, 21153, 8365}, {175, 6362, 4603}, {225, 4603, 13758},
            {250, 13759, 13760}, {275, 13888, 13889},
        },
    },
    Training = {
        Blacksmithing = {
            [150] = {
                title = 'Expert Blacksmithing', rank = 125, level = 20,
                npcID = {Alliance = 10276, Horde = 4596},
            },
        },
        Cooking = {
            [150] = {
                title = 'Expert Cookbook', rank = 125, itemID = 16072,
                npcID = {Alliance = 3955, Horde = 12033},
            },
            [225] = {
                title = 'Clamlette Surprise', rank = 225, level = 35,
                questID = {Alliance = 6610, Horde = 6610}, npcID = {Alliance = 8125, Horde = 8125},
            },
        },
        ['First Aid'] = {
            [150] = {
                title = 'Expert First Aid - Under Wraps', rank = 125, itemID = 16084,
                npcID = {Alliance = 2805, Horde = 13476},
            },
            [225] = {
                title = 'Triage', rank = 225, level = 35,
                questID = {Alliance = 6624, Horde = 6622}, npcID = {Alliance = 12939, Horde = 12920},
            },
        },
        Fishing = {
            [150] = {
                title = 'Expert Fishing - The Bass and You', rank = 125, level = 20, itemID = 16083,
                npcID = {Alliance = 2626, Horde = 2626},
            },
            [225] = {
                title = 'Nat Pagle, Angler Extreme', rank = 225, level = 35,
                questID = {Alliance = 6607, Horde = 6607}, npcID = {Alliance = 12919, Horde = 12919},
            },
        },
    },
}
