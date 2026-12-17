-- GF's faction rewards (ADR 0004): for each faction in RepeatableData, what it sells or gives, the
-- standing each reward needs, its kind (gear, recipe, other), whether it is soulbound, and its cost.
-- price: the full vendor price in copper (a higher standing can lower it). currency: {id, amount} where
-- the cost is a currency (see currencies). token: {item, amount} where it is paid in items. quests: the
-- reward comes from these quests. standing "Neutral": the vendor asks no standing.
-- checked: the day the faction's Wowhead Forever page was read; nil while that read is still queued and
-- only the client's own item gates are known. rewards = {} with a checked date: no rewards found.
-- Built offline by GF's private build_faction_rewards.py; do not edit by hand.
local _, ns = ...

ns.FactionRewardData = {
  version = 1,
  factions = {
    [21] = {checked="2026-12-09",rewards={ -- Booty Bay
      {item=274745,standing="Friendly",kind="gear",soulbound=true,level=30,price=11042,vendors={265575}}, -- Deckswabber's Mitts
      {item=274746,standing="Friendly",kind="gear",soulbound=true,level=30,price=14775,vendors={265575}}, -- Sea Giant's Toe Ring
      {item=274747,standing="Friendly",kind="gear",soulbound=true,level=30,price=10322,vendors={265575}}, -- Soggy Boots
      {item=274748,standing="Honored",kind="gear",soulbound=true,level=30,price=31088,vendors={265575}}, -- Booty Bay Bruiser's Buckshot
      {item=274749,standing="Honored",kind="gear",soulbound=true,level=30,price=16643,vendors={265575}}, -- Souvenir Sea Shell
      {item=274022,standing="Revered",kind="other",soulbound=true,price=50000,vendors={265575}}, -- Tough Guy's Eyepatch
    }},
    [47] = {checked="2026-12-09",rewards={}}, -- Ironforge: no rewards found
    [54] = {checked="2026-12-09",rewards={}}, -- Gnomeregan Exiles: no rewards found
    [59] = {checked="2026-12-09",rewards={ -- Thorium Brotherhood
      {item=17018,standing="Friendly",kind="recipe",soulbound=true,price=80000,vendors={12944}}, -- Pattern: Flarecore Gloves
      {item=17022,standing="Friendly",kind="recipe",soulbound=true,price=150000,vendors={12944}}, -- Pattern: Corehound Boots
      {item=17023,standing="Friendly",kind="recipe",soulbound=true,price=160000,vendors={12944}}, -- Pattern: Molten Helm
      {item=17051,standing="Friendly",kind="recipe",soulbound=true,price=70000,vendors={12944}}, -- Plans: Dark Iron Bracers
      {item=19444,standing="Friendly",kind="recipe",soulbound=true,price=30000,vendors={12944}}, -- Formula: Enchant Weapon - Strength
      {item=20761,standing="Friendly",kind="recipe",soulbound=true,price=120000,vendors={12944}}, -- Recipe: Transmute Elemental Fire
      {item=17017,standing="Honored",kind="recipe",soulbound=true,price=180000,vendors={12944}}, -- Pattern: Flarecore Mantle
      {item=17025,standing="Honored",kind="recipe",soulbound=true,price=160000,vendors={12944}}, -- Pattern: Black Dragonscale Boots
      {item=17049,standing="Honored",kind="recipe",soulbound=true,price=90000,vendors={12944}}, -- Plans: Fiery Chain Girdle
      {item=17059,standing="Honored",kind="recipe",soulbound=true,price=220000,vendors={12944}}, -- Plans: Dark Iron Reaver
      {item=17060,standing="Honored",kind="recipe",soulbound=true,price=220000,vendors={12944}}, -- Plans: Dark Iron Destroyer
      {item=19206,standing="Honored",kind="recipe",soulbound=true,price=60000,vendors={12944}}, -- Plans: Dark Iron Helm
      {item=19219,standing="Honored",kind="recipe",soulbound=true,price=60000,vendors={12944}}, -- Pattern: Flarecore Robe
      {item=19330,standing="Honored",kind="recipe",soulbound=true,price=60000,vendors={12944}}, -- Pattern: Lava Belt
      {item=19448,standing="Honored",kind="recipe",soulbound=true,price=80000,vendors={12944}}, -- Formula: Enchant Weapon - Mighty Spirit
      {item=229008,standing="Honored",kind="recipe",soulbound=true,price=100000,vendors={12944}}, -- Formula: Enchant Cloak - Greater Fire Resistance
      {item=229009,standing="Honored",kind="recipe",soulbound=true,price=100000,vendors={12944}}, -- Formula: Enchant Cloak - Greater Nature Resistance
      {item=17052,standing="Revered",kind="recipe",soulbound=true,price=180000,vendors={12944}}, -- Plans: Dark Iron Leggings
      {item=17053,standing="Revered",kind="recipe",soulbound=true,price=200000,vendors={12944}}, -- Plans: Fiery Chain Shoulders
      {item=19207,standing="Revered",kind="recipe",soulbound=true,price=80000,vendors={12944}}, -- Plans: Dark Iron Gauntlets
      {item=19208,standing="Revered",kind="recipe",soulbound=true,price=70000,vendors={12944}}, -- Plans: Black Amnesty
      {item=19209,standing="Revered",kind="recipe",soulbound=true,price=70000,vendors={12944}}, -- Plans: Blackfury
      {item=19220,standing="Revered",kind="recipe",soulbound=true,price=90000,vendors={12944}}, -- Pattern: Flarecore Leggings
      {item=19331,standing="Revered",kind="recipe",soulbound=true,price=90000,vendors={12944}}, -- Pattern: Chromatic Gauntlets
      {item=19332,standing="Revered",kind="recipe",soulbound=true,price=90000,vendors={12944}}, -- Pattern: Corehound Belt
      {item=19333,standing="Revered",kind="recipe",soulbound=true,price=90000,vendors={12944}}, -- Pattern: Molten Belt
      {item=19449,standing="Revered",kind="recipe",soulbound=true,price=100000,vendors={12944}}, -- Formula: Enchant Weapon - Mighty Intellect
      {item=19210,standing="Exalted",kind="recipe",soulbound=true,price=120000,vendors={12944}}, -- Plans: Ebon Hand
      {item=19211,standing="Exalted",kind="recipe",soulbound=true,price=120000,vendors={12944}}, -- Plans: Blackguard
      {item=19212,standing="Exalted",kind="recipe",soulbound=true,price=120000,vendors={12944}}, -- Plans: Nightfall
      {item=20040,standing="Exalted",kind="recipe",soulbound=true,price=80000,vendors={12944}}, -- Plans: Dark Iron Boots
    }},
    [67] = {checked="2026-12-09",rewards={ -- Horde
      {item=270870,standing="Neutral",kind="other",soulbound=true,quests={95821}}, -- Orcish Tradeskill Signpost
    }},
    [68] = {checked="2026-12-09",rewards={}}, -- Undercity: no rewards found
    [69] = {checked="2026-12-09",rewards={}}, -- Darnassus: no rewards found
    [70] = {checked="2026-12-09",rewards={}}, -- Syndicate: no rewards found
    [72] = {checked="2026-12-09",rewards={}}, -- Stormwind: no rewards found
    [76] = {checked="2026-12-09",rewards={}}, -- Orgrimmar: no rewards found
    [81] = {checked="2026-12-09",rewards={}}, -- Thunder Bluff: no rewards found
    [87] = {checked="2026-12-09",rewards={}}, -- Bloodsail Buccaneers: no rewards found
    [92] = {checked="2026-12-09",rewards={ -- Gelkis Clan Centaur
      {item=249486,standing="Neutral",kind="recipe",soulbound=true,token={254432,15},vendors={253139,253140}}, -- Formula: Enchant Bracer - Lesser Agility
      {item=249489,standing="Neutral",kind="recipe",soulbound=true,token={254432,15},vendors={253139,253140},quests={92755}}, -- Formula: Enchant Bracer - Lesser Healing Power
      {item=250979,standing="Neutral",kind="recipe",soulbound=true,token={254432,60},vendors={253139,253140}}, -- Recipe: Greater Spellblasting Potion
      {item=250985,standing="Neutral",kind="recipe",soulbound=true,token={254432,60},vendors={253139,253140}}, -- Recipe: Greater Frenzy Potion
      {item=251390,standing="Neutral",kind="recipe",soulbound=true,token={254432,60},vendors={253139,253140}}, -- Plans: Hard Gold Gauntlet
      {item=251458,standing="Neutral",kind="recipe",soulbound=true,token={254432,60},vendors={253139,253140}}, -- Plans: Iron Morningstar
      {item=252833,standing="Neutral",kind="recipe",soulbound=true,token={254432,15},vendors={253139,253140}}, -- Pattern: Mystic Thick Armor Kit
      {item=253974,standing="Neutral",kind="recipe",soulbound=true,token={254432,15},vendors={253139,253140}}, -- Pattern: Silk Reagent Bag
      {item=254682,standing="Neutral",kind="recipe",soulbound=true,token={254432,15},vendors={253139,253140}}, -- Pattern: Stormcloth Gloves
      {item=269901,standing="Neutral",kind="recipe",soulbound=true,token={254432,60},vendors={253139,253140}}, -- Schematic: Centaur Banner Deployment Device
      {item=269903,standing="Neutral",kind="recipe",soulbound=true,token={254432,60},vendors={253139,253140},quests={1371}}, -- Schematic: Hoof-Shaped Foot Pedal
      {item=274491,standing="Neutral",kind="recipe",soulbound=true,token={254432,15},vendors={253139,253140}}, -- Pattern: Centaur Hoofwarmers
    }},
    [93] = {checked="2026-12-09",rewards={ -- Magram Clan Centaur
      {item=249486,standing="Neutral",kind="recipe",soulbound=true,token={254432,60},vendors={253139}}, -- Formula: Enchant Bracer - Lesser Agility
      {item=249489,standing="Neutral",kind="recipe",soulbound=true,token={254432,60},vendors={253139,253140},quests={92755}}, -- Formula: Enchant Bracer - Lesser Healing Power
      {item=250979,standing="Neutral",kind="recipe",soulbound=true,token={254432,15},vendors={253139}}, -- Recipe: Greater Spellblasting Potion
      {item=250985,standing="Neutral",kind="recipe",soulbound=true,token={254432,15},vendors={253139}}, -- Recipe: Greater Frenzy Potion
      {item=251390,standing="Neutral",kind="recipe",soulbound=true,token={254432,15},vendors={253139}}, -- Plans: Hard Gold Gauntlet
      {item=251458,standing="Neutral",kind="recipe",soulbound=true,token={254432,15},vendors={253139}}, -- Plans: Iron Morningstar
      {item=252833,standing="Neutral",kind="recipe",soulbound=true,token={254432,60},vendors={253139}}, -- Pattern: Mystic Thick Armor Kit
      {item=253974,standing="Neutral",kind="recipe",soulbound=true,token={254432,60},vendors={253139}}, -- Pattern: Silk Reagent Bag
      {item=254682,standing="Neutral",kind="recipe",soulbound=true,token={254432,60},vendors={253139}}, -- Pattern: Stormcloth Gloves
      {item=269901,standing="Neutral",kind="recipe",soulbound=true,token={254432,15},vendors={253139}}, -- Schematic: Centaur Banner Deployment Device
      {item=269903,standing="Neutral",kind="recipe",soulbound=true,token={254432,15},vendors={253139,253140},quests={1371}}, -- Schematic: Hoof-Shaped Foot Pedal
      {item=274491,standing="Neutral",kind="recipe",soulbound=true,token={254432,60},vendors={253139,253140}}, -- Pattern: Centaur Hoofwarmers
    }},
    [169] = {checked="2026-12-09",rewards={}}, -- Steamwheedle Cartel: no rewards found
    [270] = {checked="2026-12-09",rewards={ -- Zandalar Tribe
      {item=19766,standing="Friendly",kind="recipe",soulbound=true,price=50000,vendors={14921}}, -- Pattern: Bloodvine Boots
      {item=19771,standing="Friendly",kind="recipe",soulbound=true,price=50000,vendors={14921}}, -- Pattern: Primal Batskin Bracers
      {item=19778,standing="Friendly",kind="recipe",soulbound=true,price=50000,vendors={14921}}, -- Plans: Bloodsoul Gauntlets
      {item=19781,standing="Friendly",kind="recipe",soulbound=true,price=50000,vendors={14921}}, -- Plans: Darksoul Shoulders
      {item=20001,standing="Friendly",kind="recipe",soulbound=true,price=50000,vendors={14921}}, -- Schematic: Bloodvine Lens
      {item=20012,standing="Friendly",kind="recipe",soulbound=true,price=50000,vendors={14921}}, -- Recipe: Greater Dreamless Sleep
      {item=20757,standing="Friendly",kind="recipe",soulbound=true,price=40000,vendors={14921}}, -- Formula: Brilliant Mana Oil
      {item=19765,standing="Honored",kind="recipe",soulbound=true,price=50000,vendors={14921}}, -- Pattern: Bloodvine Leggings
      {item=19770,standing="Honored",kind="recipe",soulbound=true,price=50000,vendors={14921}}, -- Pattern: Primal Batskin Gloves
      {item=19773,standing="Honored",kind="recipe",soulbound=true,price=50000,vendors={14921}}, -- Pattern: Blood Tiger Shoulders
      {item=19777,standing="Honored",kind="recipe",soulbound=true,price=50000,vendors={14921}}, -- Plans: Bloodsoul Shoulders
      {item=19780,standing="Honored",kind="recipe",soulbound=true,price=50000,vendors={14921}}, -- Plans: Darksoul Leggings
      {item=20000,standing="Honored",kind="recipe",soulbound=true,price=120000,vendors={14921}}, -- Schematic: Bloodvine Goggles
      {item=20014,standing="Honored",kind="recipe",soulbound=true,price=50000,vendors={14921}}, -- Recipe: Major Troll's Blood Elixir
      {item=20756,standing="Honored",kind="recipe",soulbound=true,price=40000,vendors={14921}}, -- Formula: Brilliant Wizard Oil
      {item=232610,standing="Honored",kind="recipe",soulbound=true,price=40000,vendors={14921}}, -- Formula: Magnificent Trollshine
      {item=19764,standing="Revered",kind="recipe",soulbound=true,price=50000,vendors={14921}}, -- Pattern: Bloodvine Vest
      {item=19769,standing="Revered",kind="recipe",soulbound=true,price=50000,vendors={14921}}, -- Pattern: Primal Batskin Jerkin
      {item=19772,standing="Revered",kind="recipe",soulbound=true,price=50000,vendors={14921}}, -- Pattern: Blood Tiger Breastplate
      {item=19776,standing="Revered",kind="recipe",soulbound=true,price=50000,vendors={14921}}, -- Plans: Bloodsoul Breastplate
      {item=19779,standing="Revered",kind="recipe",soulbound=true,price=50000,vendors={14921}}, -- Plans: Darksoul Breastplate
      {item=20011,standing="Revered",kind="recipe",soulbound=true,price=50000,vendors={14921}}, -- Recipe: Mageblood Elixir
      {item=20013,standing="Exalted",kind="recipe",soulbound=true,price=50000,vendors={14921}}, -- Recipe: Living Action Potion
    }},
    [349] = {checked="2026-12-09",rewards={}}, -- Ravenholdt: no rewards found
    [369] = {checked="2026-12-09",rewards={ -- Gadgetzan
      {item=274750,standing="Friendly",kind="gear",soulbound=true,level=40,price=27439,vendors={265576}}, -- Reflective Wristguards
      {item=274751,standing="Friendly",kind="gear",soulbound=true,level=40,price=29423,vendors={265576}}, -- Sunburn Spaulders
      {item=274752,standing="Friendly",kind="gear",soulbound=true,level=40,price=23565,vendors={265576}}, -- Sandstorm Cover
      {item=274753,standing="Honored",kind="gear",soulbound=true,level=40,price=94614,vendors={265576}}, -- Jhordy's Misplaced Screwdriver
      {item=274754,standing="Honored",kind="gear",soulbound=true,level=40,price=37989,vendors={265576}}, -- Suspicious Spare Part
      {item=274023,standing="Revered",kind="other",soulbound=true,price=100000,vendors={265576}}, -- Stolen Wastewander Cowl
    }},
    [470] = {checked="2026-12-09",rewards={ -- Ratchet
      {item=274740,standing="Friendly",kind="gear",soulbound=true,level=20,price=4068,vendors={265574}}, -- Quilted Cloak
      {item=274741,standing="Friendly",kind="gear",soulbound=true,level=20,price=5445,vendors={265574}}, -- Rumpled Kilt
      {item=274742,standing="Friendly",kind="gear",soulbound=true,level=20,price=3442,vendors={265574}}, -- Ratchet Wristwraps
      {item=274743,standing="Honored",kind="gear",soulbound=true,level=20,price=6581,vendors={265574}}, -- Defective Samophlange
      {item=274744,standing="Honored",kind="gear",soulbound=true,level=20,price=16516,vendors={265574}}, -- Barrens Basher
      {item=274021,standing="Revered",kind="other",soulbound=true,price=20000,vendors={265574}}, -- Barrens Headband
    }},
    [471] = {checked="2026-12-09",rewards={}}, -- Wildhammer Clan: no rewards found
    [530] = {checked="2026-12-09",rewards={}}, -- Darkspear Trolls: no rewards found
    [576] = {checked="2026-12-09",rewards={ -- Timbermaw Hold
      {item=13484,standing="Friendly",kind="recipe",soulbound=true,price=15000,vendors={11557}}, -- Recipe: Transmute Earth to Water
      {item=20253,standing="Friendly",kind="recipe",soulbound=true,price=16000,vendors={11557}}, -- Pattern: Warbear Harness
      {item=20254,standing="Friendly",kind="recipe",soulbound=true,price=20000,vendors={11557}}, -- Pattern: Warbear Woolies
      {item=22392,standing="Friendly",kind="recipe",soulbound=true,price=25000,vendors={11557}}, -- Formula: Enchant 2H Weapon - Agility
      {item=19202,standing="Honored",kind="recipe",soulbound=true,price=22000,vendors={11557}}, -- Pattern: Heavy Timbermaw Belt
      {item=19215,standing="Honored",kind="recipe",soulbound=true,price=22000,vendors={11557}}, -- Pattern: Wisdom of the Timbermaw
      {item=19326,standing="Honored",kind="recipe",soulbound=true,price=22000,vendors={11557}}, -- Pattern: Might of the Timbermaw
      {item=19445,standing="Honored",kind="recipe",soulbound=true,price=30000,vendors={11557}}, -- Formula: Enchant Weapon - Agility
      {item=19204,standing="Revered",kind="recipe",soulbound=true,price=40000,vendors={11557}}, -- Pattern: Heavy Timbermaw Boots
      {item=19218,standing="Revered",kind="recipe",soulbound=true,price=40000,vendors={11557}}, -- Pattern: Mantle of the Timbermaw
      {item=19327,standing="Revered",kind="recipe",soulbound=true,price=40000,vendors={11557}}, -- Pattern: Timbermaw Brawlers
      {item=228982,standing="Revered",kind="recipe",soulbound=true,price=100000,vendors={11557}}, -- Formula: Enchant Shield - Law of Nature
      {item=251469,standing="Revered",kind="recipe",soulbound=true,price=100000,vendors={11557}}, -- Plans: Stormcarver
      {item=251470,standing="Revered",kind="recipe",soulbound=true,price=100000,vendors={11557}}, -- Plans: Bagh Nakh
      {item=21326,standing="Exalted",kind="gear",soulbound=true,quests={8481}}, -- Defender of the Timbermaw
    }},
    [577] = {checked="2026-12-09",rewards={ -- Everlook
      {item=274755,standing="Friendly",kind="gear",soulbound=true,level=50,price=30955,vendors={265577}}, -- Steamwheedle Grips
      {item=274756,standing="Friendly",kind="gear",soulbound=true,level=50,price=58416,vendors={265577}}, -- Impractical Headwarmer
      {item=274757,standing="Friendly",kind="gear",soulbound=true,level=50,price=46779,vendors={265577}}, -- Substandard Belt Chain
      {item=274758,standing="Friendly",kind="gear",soulbound=true,level=50,price=109560,vendors={265577}}, -- Coldmetal Guard
      {item=274759,standing="Honored",kind="gear",soulbound=true,level=50,price=75407,vendors={265577}}, -- Everlook Pathcarver
      {item=274760,standing="Honored",kind="gear",soulbound=true,level=50,price=75687,vendors={265577}}, -- Everlook Delivery Bot
      {item=274761,standing="Honored",kind="gear",soulbound=true,level=50,price=75960,vendors={265577}}, -- Parachute-Priest Pager
      {item=274024,standing="Revered",kind="other",soulbound=true,price=250000,vendors={265577}}, -- Fizzbolt's Fashionable Fedora
    }},
    [589] = {checked="2026-12-09",rewards={ -- Wintersaber Trainers
      {item=13086,standing="Exalted",kind="other",soulbound=true,level=60,price=11250000,vendors={10618}}, -- Reins of the Winterspring Frostsaber
    }},
    [2586] = {checked="2026-12-09",rewards={ -- Azeroth Commerce Authority
      {item=249476,standing="Neutral",kind="recipe",soulbound=true,currency={3402,45},vendors={256732}}, -- Formula: Mystic Mushroom
      {item=249477,standing="Neutral",kind="recipe",soulbound=true,currency={3402,45},vendors={256732}}, -- Formula: Tenets of the Silver Hand
      {item=249478,standing="Neutral",kind="recipe",soulbound=true,currency={3402,45},vendors={256732}}, -- Formula: Polished Driftwood Icon
      {item=249479,standing="Neutral",kind="recipe",soulbound=true,currency={3402,45},vendors={256732}}, -- Formula: Enchant Weapon - Insight
      {item=249480,standing="Neutral",kind="recipe",soulbound=true,currency={3402,45},vendors={256732}}, -- Formula: Enchant Weapon - Recovery
      {item=249481,standing="Neutral",kind="recipe",soulbound=true,currency={3402,45},vendors={256732}}, -- Formula: Enchant Weapon - Revelation
      {item=249482,standing="Neutral",kind="recipe",soulbound=true,currency={3402,45},vendors={256732}}, -- Formula: Glimmering Staff
      {item=249483,standing="Neutral",kind="recipe",soulbound=true,currency={3402,45},vendors={256732}}, -- Formula: Soulstaff
      {item=249484,standing="Neutral",kind="recipe",soulbound=true,currency={3402,45},vendors={256732}}, -- Formula: Orb of Mystic Insight
      {item=249485,standing="Neutral",kind="recipe",soulbound=true,currency={3402,45},vendors={256732}}, -- Formula: Orb of Souls
      {item=249493,standing="Neutral",kind="recipe",soulbound=true,currency={3402,120},vendors={256732}}, -- Formula: Talons of Wrath
      {item=249494,standing="Neutral",kind="recipe",soulbound=true,currency={3402,120},vendors={256732}}, -- Formula: Libram of Invocation
      {item=249495,standing="Neutral",kind="recipe",soulbound=true,currency={3402,120},vendors={256732}}, -- Formula: Totem of Ancestral Protection
      {item=249496,standing="Neutral",kind="recipe",soulbound=true,currency={3402,120},vendors={256732}}, -- Formula: Enchant Necklace - Strength
      {item=249502,standing="Neutral",kind="recipe",soulbound=true,currency={3402,120},vendors={256732}}, -- Formula: Enchant Necklace - Spell Power
      {item=249503,standing="Neutral",kind="recipe",soulbound=true,currency={3402,120},vendors={256732}}, -- Formula: Enchant Necklace - Healing Power
      {item=249504,standing="Neutral",kind="recipe",soulbound=true,currency={3402,120},vendors={256732}}, -- Formula: Enchant Necklace - Agility
      {item=249505,standing="Neutral",kind="recipe",soulbound=true,currency={3402,120},vendors={256732}}, -- Formula: Enchant Necklace - Deflection
      {item=249506,standing="Neutral",kind="recipe",soulbound=true,currency={3402,120},vendors={256732}}, -- Formula: Radiant Staff
      {item=249507,standing="Neutral",kind="recipe",soulbound=true,currency={3402,120},vendors={256732}}, -- Formula: Dreamstaff
      {item=249508,standing="Neutral",kind="recipe",soulbound=true,currency={3402,120},vendors={256732}}, -- Formula: Truesilver Conduit
      {item=249509,standing="Neutral",kind="recipe",soulbound=true,currency={3402,120},vendors={256732}}, -- Formula: Twisting Essence Jar
      {item=249510,standing="Neutral",kind="recipe",soulbound=true,currency={3402,120},vendors={256732}}, -- Formula: Enchant Chest - Absorption
      {item=249525,standing="Neutral",kind="recipe",soulbound=true,currency={3402,240},vendors={256732}}, -- Formula: Enchant 2H Weapon - Mighty Spell Power
      {item=249526,standing="Neutral",kind="recipe",soulbound=true,currency={3402,240},vendors={256732}}, -- Formula: Enchant 2H Weapon - Mighty Healing Power
      {item=249529,standing="Neutral",kind="recipe",soulbound=true,currency={3402,240},vendors={256732}}, -- Formula: Idol of the Dream
      {item=249530,standing="Neutral",kind="recipe",soulbound=true,currency={3402,240},vendors={256732}}, -- Formula: Libram of Holy Alacrity
      {item=249532,standing="Neutral",kind="recipe",soulbound=true,currency={3402,240},vendors={256732}}, -- Formula: Totem of Thunder
      {item=249534,standing="Neutral",kind="recipe",soulbound=true,currency={3402,240},vendors={256732}}, -- Formula: Enchant Gloves - Arcane Power
      {item=249535,standing="Neutral",kind="recipe",soulbound=true,currency={3402,240},vendors={256732}}, -- Formula: Enchant Gloves - Natural Power
      {item=249536,standing="Neutral",kind="recipe",soulbound=true,currency={3402,240},vendors={256732}}, -- Formula: Enchant Gloves - Holy Power
      {item=249537,standing="Neutral",kind="recipe",soulbound=true,currency={3402,180},vendors={256732}}, -- Formula: Brilliant Wand
      {item=249538,standing="Neutral",kind="recipe",soulbound=true,currency={3402,240},vendors={256732}}, -- Formula: Enchant Bracer - Superior Intellect
      {item=249539,standing="Neutral",kind="recipe",soulbound=true,currency={3402,240},vendors={256732}}, -- Formula: Enchant Bracer - Superior Deflection
      {item=249885,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256731}}, -- Recipe: Venomous Smoothie
      {item=249886,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256731}}, -- Recipe: Slimy Smoothie
      {item=249887,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256731}}, -- Recipe: Mrrggl Smrrthle
      {item=249888,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={256731}}, -- Recipe: Calcified Smoothie
      {item=249889,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={256731}}, -- Recipe: Spicy Smoothie
      {item=249890,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={256731}}, -- Recipe: Wicked Smoothie
      {item=250364,standing="Neutral",kind="recipe",soulbound=true,currency={3402,180},vendors={256729}}, -- Recipe: Elixir of Cunning
      {item=250365,standing="Neutral",kind="recipe",soulbound=true,currency={3402,180},vendors={256729}}, -- Recipe: Elixir of the Phalanx
      {item=250367,standing="Neutral",kind="recipe",soulbound=true,currency={3402,45},vendors={256729}}, -- Recipe: Lesser Cleric's Elixir
      {item=250369,standing="Neutral",kind="recipe",soulbound=true,currency={3402,120},vendors={256729}}, -- Recipe: Greater Cleric's Elixir
      {item=250371,standing="Neutral",kind="recipe",soulbound=true,currency={3402,120},vendors={256729}}, -- Recipe: Elixir of Greater Fortitude
      {item=250372,standing="Neutral",kind="recipe",soulbound=true,currency={3402,180},vendors={256729}}, -- Recipe: Elixir of Wicked Regeneration
      {item=250373,standing="Neutral",kind="recipe",soulbound=true,currency={3402,180},vendors={256729}}, -- Recipe: Elixir of the Owl
      {item=250374,standing="Neutral",kind="recipe",soulbound=true,currency={3402,180},vendors={256729}}, -- Recipe: Elixir of Sages
      {item=250376,standing="Neutral",kind="recipe",soulbound=true,currency={3402,45},vendors={256729}}, -- Recipe: Lesser Mageblood Elixir
      {item=250377,standing="Neutral",kind="recipe",soulbound=true,currency={3402,120},vendors={256729}}, -- Recipe: Greater Mageblood Elixir
      {item=250378,standing="Neutral",kind="recipe",soulbound=true,currency={3402,45},vendors={256729}}, -- Recipe: Lesser Arcane Elixir
      {item=250379,standing="Neutral",kind="recipe",soulbound=true,currency={3402,180},vendors={256729}}, -- Recipe: Elixir of Nature Power
      {item=250381,standing="Neutral",kind="recipe",soulbound=true,currency={3402,45},vendors={256729}}, -- Recipe: Elixir of Lesser Spirit
      {item=250383,standing="Neutral",kind="recipe",soulbound=true,currency={3402,120},vendors={256729}}, -- Recipe: Elixir of Greater Spirit
      {item=250384,standing="Neutral",kind="recipe",soulbound=true,currency={3402,180},vendors={256729}}, -- Recipe: Elixir of the Whale
      {item=250386,standing="Neutral",kind="recipe",soulbound=true,currency={3402,180},vendors={256729}}, -- Recipe: Elixir of Ferocity
      {item=250387,standing="Neutral",kind="recipe",soulbound=true,currency={3402,240},vendors={256729}}, -- Recipe: Elixir of the Grizzly
      {item=250388,standing="Neutral",kind="recipe",soulbound=true,currency={3402,45},vendors={256729}}, -- Recipe: Elixir of Lesser Intellect
      {item=250978,standing="Neutral",kind="recipe",soulbound=true,currency={3402,45},vendors={256729}}, -- Recipe: Spellblasting Potion
      {item=250981,standing="Neutral",kind="recipe",soulbound=true,currency={3402,180},vendors={256729}}, -- Recipe: Major Spellblasting Potion
      {item=250984,standing="Neutral",kind="recipe",soulbound=true,currency={3402,45},vendors={256729}}, -- Recipe: Frenzy Potion
      {item=250987,standing="Neutral",kind="recipe",soulbound=true,currency={3402,240},vendors={256729}}, -- Recipe: Major Frenzy Potion
      {item=250990,standing="Neutral",kind="recipe",soulbound=true,currency={3402,45},vendors={256729}}, -- Recipe: Mender's Potion
      {item=250993,standing="Neutral",kind="recipe",soulbound=true,currency={3402,180},vendors={256729}}, -- Recipe: Major Mender's Potion
      {item=250994,standing="Neutral",kind="recipe",soulbound=true,currency={3402,180},vendors={256729}}, -- Recipe: Potion of Venomous Blood
      {item=250995,standing="Neutral",kind="recipe",soulbound=true,currency={3402,180},vendors={256729}}, -- Recipe: Caustic Smog Potion
      {item=250997,standing="Neutral",kind="recipe",soulbound=true,currency={3402,120},vendors={256729}}, -- Recipe: Dragonfire Potion
      {item=250998,standing="Neutral",kind="recipe",soulbound=true,currency={3402,180},vendors={256729}}, -- Recipe: Potion of Elemental Purging
      {item=251355,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256730}}, -- Plans: Veteran's Boots
      {item=251356,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256730}}, -- Plans: Guard's Boots
      {item=251357,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256730}}, -- Plans: Protector's Boots
      {item=251358,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256730}}, -- Plans: Acolyte's Boots
      {item=251359,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256730}}, -- Plans: Crusader's Boots
      {item=251360,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256730}}, -- Plans: Veteran's Gloves
      {item=251361,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256730}}, -- Plans: Guard's Gloves
      {item=251362,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256730}}, -- Plans: Protector's Gloves
      {item=251363,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256730}}, -- Plans: Acolyte's Gloves
      {item=251364,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256730}}, -- Plans: Crusader's Gloves
      {item=251365,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256730}}, -- Plans: Veteran's Chain Belt
      {item=251366,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256730}}, -- Plans: Guard's Chain Belt
      {item=251367,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256730}}, -- Plans: Protector's Chain Belt
      {item=251368,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256730}}, -- Plans: Acolyte's Chain Belt
      {item=251369,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256730}}, -- Plans: Crusader's Chain Belt
      {item=251370,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256730}}, -- Plans: Veteran's Silvered Chain Shirt
      {item=251371,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256730}}, -- Plans: Guard's Silvered Chain Shirt
      {item=251372,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256730}}, -- Plans: Protector's Silvered Chain Shirt
      {item=251373,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256730}}, -- Plans: Acolyte's Silvered Chain Shirt
      {item=251374,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256730}}, -- Plans: Crusader's Silvered Chain Shirt
      {item=251375,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256730}}, -- Plans: Veteran's Silvered Chain Leggings
      {item=251376,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256730}}, -- Plans: Guard's Silvered Chain Leggings
      {item=251377,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256730}}, -- Plans: Protector's Silvered Chain Leggings
      {item=251378,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256730}}, -- Plans: Acolyte's Silvered Chain Leggings
      {item=251379,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256730}}, -- Plans: Crusader's Silvered Chain Leggings
      {item=251380,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256730}}, -- Plans: Veteran's Silvered Chain Helm
      {item=251381,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256730}}, -- Plans: Guard's Silvered Chain Helm
      {item=251382,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256730}}, -- Plans: Protector's Silvered Chain Helm
      {item=251383,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256730}}, -- Plans: Acolyte's Silvered Chain Helm
      {item=251384,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256730}}, -- Plans: Crusader's Silvered Chain Helm
      {item=251413,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={256730}}, -- Plans: Officer's Sabatons
      {item=251414,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={256730}}, -- Plans: Sentinel's Sabatons
      {item=251415,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={256730}}, -- Plans: Warder's Sabatons
      {item=251416,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={256730}}, -- Plans: Prefect's Sabatons
      {item=251417,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={256730}}, -- Plans: Justicar's Sabatons
      {item=251418,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={256730}}, -- Plans: Officer's Gauntlet
      {item=251419,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={256730}}, -- Plans: Sentinel's Gauntlet
      {item=251420,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={256730}}, -- Plans: Warder's Gauntlet
      {item=251421,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={256730}}, -- Plans: Prefect's Gauntlet
      {item=251422,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={256730}}, -- Plans: Justicar's Gauntlet
      {item=251423,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={256730}}, -- Plans: Officer's Waistguard
      {item=251424,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={256730}}, -- Plans: Sentinel's Waistguard
      {item=251425,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={256730}}, -- Plans: Warder's Waistguard
      {item=251426,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={256730}}, -- Plans: Prefect's Waistguard
      {item=251427,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={256730}}, -- Plans: Justicar's Waistguard
      {item=251428,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={256730}}, -- Plans: Officer's Pauldrons
      {item=251429,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={256730}}, -- Plans: Sentinel's Pauldrons
      {item=251430,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={256730}}, -- Plans: Warder's Pauldrons
      {item=251431,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={256730}}, -- Plans: Prefect's Pauldrons
      {item=251432,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={256730}}, -- Plans: Justicar's Pauldrons
      {item=251433,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={256730}}, -- Plans: Officer's Wristguard
      {item=251434,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={256730}}, -- Plans: Sentinel's Wristguard
      {item=251435,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={256730}}, -- Plans: Warder's Wristguard
      {item=251436,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={256730}}, -- Plans: Prefect's Wristguard
      {item=251437,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={256730}}, -- Plans: Justicar's Wristguards
      {item=251447,standing="Neutral",kind="recipe",soulbound=true,currency={3402,120},vendors={256730}}, -- Plans: Enriched Thorium Breastplate
      {item=251448,standing="Neutral",kind="recipe",soulbound=true,currency={3402,120},vendors={256730}}, -- Plans: Enriched Thorium Leggings
      {item=251449,standing="Neutral",kind="recipe",soulbound=true,currency={3402,120},vendors={256730}}, -- Plans: Enriched Thorium Helm
      {item=251465,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={256730}}, -- Plans: Thorium Greatmace
      {item=251466,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={256730}}, -- Plans: Thorium Cestus
      {item=251471,standing="Neutral",kind="recipe",soulbound=true,currency={3402,120},vendors={256730}}, -- Plans: Legionite Glaive
      {item=252765,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256734}}, -- Pattern: Brawler's Leather Belt
      {item=252766,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256734}}, -- Pattern: Trapper's Leather Belt
      {item=252767,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256734}}, -- Pattern: Defender's Leather Belt
      {item=252768,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256734}}, -- Pattern: Totemic Leather Belt
      {item=252769,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256734}}, -- Pattern: Stormrider's Leather Belt
      {item=252770,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256734}}, -- Pattern: Wisdom's Leather Belt
      {item=252777,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256734}}, -- Pattern: Brawler's Leather Gloves
      {item=252778,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256734}}, -- Pattern: Trapper's Leather Gloves
      {item=252779,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256734}}, -- Pattern: Defender's Leather Gloves
      {item=252780,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256734}}, -- Pattern: Totemic Leather Gloves
      {item=252781,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256734}}, -- Pattern: Stormrider's Leather Gloves
      {item=252782,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256734}}, -- Pattern: Wisdom's Leather Gloves
      {item=252786,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256734}}, -- Pattern: Brawler's Leather Boots
      {item=252787,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256734}}, -- Pattern: Trapper's Leather Boots
      {item=252788,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256734}}, -- Pattern: Defender's Leather Boots
      {item=252789,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256734}}, -- Pattern: Totemic Leather Boots
      {item=252790,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256734}}, -- Pattern: Stormrider's Leather Boots
      {item=252791,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256734}}, -- Pattern: Wisdom's Leather Boots
      {item=252798,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256734}}, -- Pattern: Brawler's Leather Hood
      {item=252799,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256734}}, -- Pattern: Trapper's Leather Hood
      {item=252800,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256734}}, -- Pattern: Defender's Leather Hood
      {item=252801,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256734}}, -- Pattern: Totemic Leather Hood
      {item=252802,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256734}}, -- Pattern: Stormrider's Leather Hood
      {item=252803,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256734}}, -- Pattern: Wisdom's Leather Hood
      {item=252805,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256734}}, -- Pattern: Brawler's Leather Tunic
      {item=252806,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256734}}, -- Pattern: Trapper's Leather Tunic
      {item=252807,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256734}}, -- Pattern: Defender's Leather Tunic
      {item=252808,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256734}}, -- Pattern: Totemic Leather Tunic
      {item=252809,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256734}}, -- Pattern: Stormrider's Leather Tunic
      {item=252810,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256734}}, -- Pattern: Wisdom's Leather Tunic
      {item=252820,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256734}}, -- Pattern: Brawler's Leather Legguards
      {item=252821,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256734}}, -- Pattern: Trapper's Leather Legguards
      {item=252822,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256734}}, -- Pattern: Defender's Leather Kilt
      {item=252823,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256734}}, -- Pattern: Totemic Leather Leggings
      {item=252824,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256734}}, -- Pattern: Stormrider's Leather Kilt
      {item=252825,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256734}}, -- Pattern: Wisdom's Leather Leggings
      {item=252834,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={256734}}, -- Pattern: Forceful Thick Armor Kit
      {item=252836,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={256734}}, -- Pattern: Prowler's Leather Gloves
      {item=252837,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={256734}}, -- Pattern: Skulker's Leather Gloves
      {item=252838,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={256734}}, -- Pattern: Stalker's Leather Gloves
      {item=252839,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={256734}}, -- Pattern: Warden's Leather Gloves
      {item=252840,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={256734}}, -- Pattern: Skirmisher's Leather Gloves
      {item=252841,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={256734}}, -- Pattern: Skycaller's Leather Gloves
      {item=252842,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={256734}}, -- Pattern: Mender's Leather Gloves
      {item=252848,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={256734}}, -- Pattern: Prowler's Leather Shoulders
      {item=252849,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={256734}}, -- Pattern: Skulker's Leather Shoulder
      {item=252850,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={256734}}, -- Pattern: Warden's Leather Shoulders
      {item=252851,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={256734}}, -- Pattern: Skycaller's Leather Shoulders
      {item=252852,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={256734}}, -- Pattern: Mender's Leather Shoulders
      {item=252853,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={256734}}, -- Pattern: Prowler's Leather Bracers
      {item=252854,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={256734}}, -- Pattern: Skulker's Leather Bracers
      {item=252855,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={256734}}, -- Pattern: Warden's Leather Bracers
      {item=252856,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={256734}}, -- Pattern: Skycaller's Leather Bracers
      {item=252857,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={256734}}, -- Pattern: Mender's Leather Bracers
      {item=252860,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={256734}}, -- Pattern: Prowler's Leather Boots
      {item=252861,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={256734}}, -- Pattern: Skulker's Leather Boots
      {item=252862,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={256734}}, -- Pattern: Warden's Leather Boots
      {item=252863,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={256734}}, -- Pattern: Skycaller's Leather Boots
      {item=252864,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={256734}}, -- Pattern: Mender's Leather Boots
      {item=252872,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={256734}}, -- Pattern: Prowler's Leather Waistguard
      {item=252873,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={256734}}, -- Pattern: Skulker's Leather Waistguard
      {item=252874,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={256734}}, -- Pattern: Warden's Leather Waistguard
      {item=252875,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={256734}}, -- Pattern: Skycaller's Leather Waistguard
      {item=252876,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={256734}}, -- Pattern: Mender's Leather Waistguard
      {item=252900,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={256734}}, -- Pattern: Stalker's Mail Shoulders
      {item=252901,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={256734}}, -- Pattern: Skycaller's Mail Shoulders
      {item=252902,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={256734}}, -- Pattern: Skirmisher's Mail Shoulders
      {item=252903,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={256734}}, -- Pattern: Mender's Mail Shoulders
      {item=252904,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={256734}}, -- Pattern: Stalker's Mail Bracers
      {item=252905,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={256734}}, -- Pattern: Skycaller's Mail Bracers
      {item=252906,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={256734}}, -- Pattern: Skirmisher's Mail Bracers
      {item=252907,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={256734}}, -- Pattern: Mender's Mail Bracers
      {item=252910,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={256734}}, -- Pattern: Stalker's Mail Sabatons
      {item=252911,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={256734}}, -- Pattern: Skycaller's Mail Sabatons
      {item=252912,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={256734}}, -- Pattern: Skirmisher's Mail Sabatons
      {item=252913,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={256734}}, -- Pattern: Mender's Mail Sabatons
      {item=252922,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={256734}}, -- Pattern: Stalker's Mail Belt
      {item=252923,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={256734}}, -- Pattern: Skycaller's Mail Belt
      {item=252924,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={256734}}, -- Pattern: Skirmisher's Mail Belt
      {item=252925,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={256734}}, -- Pattern: Mender's Mail Belt
      {item=252941,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={256734}}, -- Pattern: Mystic Rugged Armor Kit
      {item=253890,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256735}}, -- Pattern: Pristine Boots
      {item=253892,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256735}}, -- Pattern: Silky Boots
      {item=253894,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256735}}, -- Pattern: Flame Boots
      {item=253896,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256735}}, -- Pattern: Shadow Boots
      {item=253898,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256735}}, -- Pattern: Pearly Boots
      {item=253900,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256735}}, -- Pattern: Shining Boots
      {item=253914,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256735}}, -- Pattern: Pristine Gloves
      {item=253916,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256735}}, -- Pattern: Silky Gloves
      {item=253918,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256735}}, -- Pattern: Flame Gloves
      {item=253920,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256735}}, -- Pattern: Shadow Gloves
      {item=253922,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256735}}, -- Pattern: Pearly Gloves
      {item=253924,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256735}}, -- Pattern: Shining Gloves
      {item=253926,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256735}}, -- Pattern: Pristine Sash
      {item=253928,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256735}}, -- Pattern: Silky Sash
      {item=253930,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256735}}, -- Pattern: Flame Sash
      {item=253932,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256735}}, -- Pattern: Shadow Sash
      {item=253934,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256735}}, -- Pattern: Pearly Sash
      {item=253936,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256735}}, -- Pattern: Shining Sash
      {item=253950,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256735}}, -- Pattern: Pristine Circlet
      {item=253952,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256735}}, -- Pattern: Silky Circlet
      {item=253954,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256735}}, -- Pattern: Flame Circlet
      {item=253956,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256735}}, -- Pattern: Shadow Circlet
      {item=253958,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256735}}, -- Pattern: Pearly Circlet
      {item=253960,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256735}}, -- Pattern: Shining Circlet
      {item=253962,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256735}}, -- Pattern: Pristine Gown
      {item=253964,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256735}}, -- Pattern: Silky Gown
      {item=253966,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256735}}, -- Pattern: Flame Gown
      {item=253968,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256735}}, -- Pattern: Shadow Gown
      {item=253970,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256735}}, -- Pattern: Pearly Gown
      {item=253972,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256735}}, -- Pattern: Shining Gown
      {item=253988,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256735}}, -- Pattern: Pristine Leggings
      {item=253990,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256735}}, -- Pattern: Silky Leggings
      {item=253992,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256735}}, -- Pattern: Flame Leggings
      {item=253994,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256735}}, -- Pattern: Shadow Leggings
      {item=253996,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256735}}, -- Pattern: Pearly Leggings
      {item=253998,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256735}}, -- Pattern: Shining Leggings
      {item=254024,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={256735}}, -- Pattern: Frothing Handwraps
      {item=254026,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={256735}}, -- Pattern: Fiery Handwraps
      {item=254028,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={256735}}, -- Pattern: Black Handwraps
      {item=254030,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={256735}}, -- Pattern: Golden Handwraps
      {item=254032,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={256735}}, -- Pattern: Radiant Handwraps
      {item=254036,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={256735}}, -- Pattern: Mageweave Reagent Bag
      {item=254050,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={256735}}, -- Pattern: Nethergeld Shoulders
      {item=254052,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={256735}}, -- Pattern: Netherfroth Shoulders
      {item=254054,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={256735}}, -- Pattern: Netherflame Shoulders
      {item=254056,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={256735}}, -- Pattern: Netherpearl Shoulders
      {item=254058,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={256735}}, -- Pattern: Nethershine Shoulders
      {item=254060,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={256735}}, -- Pattern: Netherlight Shoulders
      {item=254062,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={256735}}, -- Pattern: Nethergeld Cuffs
      {item=254064,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={256735}}, -- Pattern: Netherfroth Cuffs
      {item=254066,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={256735}}, -- Pattern: Netherflame Cuffs
      {item=254068,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={256735}}, -- Pattern: Netherpearl Cuffs
      {item=254070,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={256735}}, -- Pattern: Nethershine Cuffs
      {item=254072,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={256735}}, -- Pattern: Netherlight Cuffs
      {item=254080,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={256735}}, -- Pattern: Runecloth Reagent Bag
      {item=254082,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={256735}}, -- Pattern: Gilded Waistcord
      {item=254084,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={256735}}, -- Pattern: Frothing Waistcord
      {item=254086,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={256735}}, -- Pattern: Fiery Waistcord
      {item=254088,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={256735}}, -- Pattern: Black Waistcord
      {item=254090,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={256735}}, -- Pattern: Golden Waistcord
      {item=254092,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={256735}}, -- Pattern: Radiant Waistcord
      {item=254108,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={256735}}, -- Pattern: Gilded Sandals
      {item=254110,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={256735}}, -- Pattern: Frothing Sandals
      {item=254112,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={256735}}, -- Pattern: Fiery Sandals
      {item=254114,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={256735}}, -- Pattern: Black Sandals
      {item=254116,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={256735}}, -- Pattern: Golden Sandals
      {item=254118,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={256735}}, -- Pattern: Radiant Sandals
      {item=264201,standing="Neutral",kind="recipe",soulbound=false,currency={3402,45},vendors={256733}}, -- Schematic: SAF-T Tabs
      {item=264202,standing="Neutral",kind="recipe",soulbound=false,currency={3402,45},vendors={256733}}, -- Schematic: SAF-T Dynamite
      {item=264203,standing="Neutral",kind="recipe",soulbound=false,currency={3402,45},vendors={256733}}, -- Schematic: SAF-T Copper Bomb
      {item=264204,standing="Neutral",kind="recipe",soulbound=false,currency={3402,45},vendors={256733}}, -- Schematic: EZ-Thro Wrap
      {item=264205,standing="Neutral",kind="recipe",soulbound=false,currency={3402,45},vendors={256733}}, -- Schematic: EZ-Thro Copper Bomb XL
      {item=264206,standing="Neutral",kind="recipe",soulbound=false,currency={3402,45},vendors={256733}}, -- Schematic: No Slip SAF-T Padding
      {item=264209,standing="Neutral",kind="recipe",soulbound=false,currency={3402,180},vendors={256733}}, -- Schematic: SAF-T Bell
      {item=264211,standing="Neutral",kind="recipe",soulbound=false,currency={3402,180},vendors={256733}}, -- Schematic: EZ-Thro Fireproof Fuse
      {item=264216,standing="Neutral",kind="recipe",soulbound=true,currency={3402,270},vendors={256733}}, -- Schematic: Emergency Field Cloak
      {item=264217,standing="Neutral",kind="recipe",soulbound=true,currency={3402,270},vendors={256733}}, -- Schematic: Compact Critter Carrier
      {item=264220,standing="Neutral",kind="recipe",soulbound=true,currency={3402,270},vendors={256733}}, -- Schematic: SAF-T Disposable Parachute
      {item=264221,standing="Neutral",kind="recipe",soulbound=true,currency={3402,270},vendors={256733}}, -- Schematic: Gnomish Army Knife
      {item=264222,standing="Neutral",kind="recipe",soulbound=true,currency={3402,270},vendors={256733}}, -- Schematic: Loot-A-Rang
      {item=264232,standing="Neutral",kind="recipe",soulbound=true,currency={3402,360},vendors={256733}}, -- Schematic: Ultrasafe Rechargeable Battery
      {item=264234,standing="Neutral",kind="recipe",soulbound=true,currency={3402,360},vendors={256733}}, -- Schematic: Gnomish Poultryizer
      {item=264235,standing="Neutral",kind="recipe",soulbound=true,currency={3402,360},vendors={256733}}, -- Schematic: Ultralight Goblin Glider
      {item=264237,standing="Neutral",kind="recipe",soulbound=true,currency={3402,360},vendors={256733}}, -- Schematic: Stealthman 52
      {item=270877,standing="Neutral",kind="other",soulbound=true,currency={3402,400},vendors={256389}}, -- Alchemy Sign
      {item=270878,standing="Neutral",kind="other",soulbound=true,currency={3402,400},vendors={256389}}, -- Blacksmithing Sign
      {item=270879,standing="Neutral",kind="other",soulbound=true,currency={3402,400},vendors={256389}}, -- Cooking Sign
      {item=270881,standing="Neutral",kind="other",soulbound=true,currency={3402,400},vendors={256389}}, -- Engineering Sign
      {item=270882,standing="Neutral",kind="other",soulbound=true,currency={3402,400},vendors={256389}}, -- Leatherworking Sign
      {item=270883,standing="Neutral",kind="other",soulbound=true,currency={3402,400},vendors={256389}}, -- Tailoring Sign
      {item=274393,standing="Neutral",kind="recipe",soulbound=true,currency={3402,240},vendors={256732}}, -- Formula: Enchant Off Hand - Wisdom
      {item=274394,standing="Neutral",kind="recipe",soulbound=true,currency={3402,240},vendors={256732}}, -- Formula: Enchant 2H Weapon - Spellblasting
      {item=274398,standing="Neutral",kind="recipe",soulbound=true,currency={3402,240},vendors={256732}}, -- Formula: Enchant Gloves - Superior Strength
      {item=274399,standing="Neutral",kind="recipe",soulbound=true,currency={3402,240},vendors={256732}}, -- Formula: Enchant Cloak - Agility
      {item=274401,standing="Neutral",kind="recipe",soulbound=true,currency={3402,240},vendors={256732}}, -- Formula: Enchant Bracer - Greater Spellpower
      {item=280321,standing="Neutral",kind="recipe",soulbound=true,currency={3402,180},vendors={256733}}, -- Schematic: Whimsical Waistwrap
      {item=280322,standing="Neutral",kind="recipe",soulbound=true,currency={3402,180},vendors={256733}}, -- Schematic: Gizmo Girdle
      {item=280323,standing="Neutral",kind="recipe",soulbound=true,currency={3402,180},vendors={256733}}, -- Schematic: Clanking Cord
      {item=280325,standing="Neutral",kind="recipe",soulbound=true,currency={3402,180},vendors={256733}}, -- Schematic: Floppy Goggles
      {item=280326,standing="Neutral",kind="recipe",soulbound=true,currency={3402,180},vendors={256733}}, -- Schematic: Bent Goggles
      {item=280327,standing="Neutral",kind="recipe",soulbound=true,currency={3402,180},vendors={256733}}, -- Schematic: Stuckbutton Goggles
      {item=280328,standing="Neutral",kind="recipe",soulbound=true,currency={3402,180},vendors={256733}}, -- Schematic: Dented Goggles
      {item=284664,standing="Neutral",kind="other",soulbound=true,currency={3402,1500},vendors={256389}}, -- Packmule Treat
      {item=285285,standing="Neutral",kind="recipe",soulbound=true,currency={3402,45},vendors={256733}}, -- Schematic: Satchel of Copper Bombs
      {item=285286,standing="Neutral",kind="recipe",soulbound=true,currency={3402,180},vendors={256733}}, -- Schematic: Satchel of Bronze Bombs
      {item=285287,standing="Neutral",kind="recipe",soulbound=true,currency={3402,270},vendors={256733}}, -- Schematic: Satchel of Iron Bombs
      {item=285288,standing="Neutral",kind="recipe",soulbound=true,currency={3402,270},vendors={256733}}, -- Schematic: Satchel of Dark Iron Bombs
      {item=285289,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={256730}}, -- Plans: Cracked Blacksmith Hammer
      {item=285290,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={256730}}, -- Plans: Mithril Blacksmith Hammer
      {item=285291,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={256730}}, -- Plans: Arcanite Blacksmith Hammer
      {item=289560,standing="Neutral",kind="recipe",soulbound=false,currency={3402,180},vendors={256732}}, -- Formula: Enchant Boots - Speed
      {item=270888,standing="Honored",kind="other",soulbound=true,currency={3402,1200},vendors={256389}}, -- Advertising License Application
      {item=262765,standing="Exalted",kind="other",soulbound=true,currency={3402,200},vendors={256389}}, -- Azeroth Commerce Authority Tabard
      {item=280449,standing="Exalted",kind="other",soulbound=true}, -- Skyborne Tabard
    }},
    [2587] = {checked="2026-12-09",rewards={ -- Durotar Supply and Logistics
      {item=249476,standing="Neutral",kind="recipe",soulbound=true,currency={3402,45},vendors={248199}}, -- Formula: Mystic Mushroom
      {item=249477,standing="Neutral",kind="recipe",soulbound=true,currency={3402,45},vendors={248199}}, -- Formula: Tenets of the Silver Hand
      {item=249478,standing="Neutral",kind="recipe",soulbound=true,currency={3402,45},vendors={248199}}, -- Formula: Polished Driftwood Icon
      {item=249479,standing="Neutral",kind="recipe",soulbound=true,currency={3402,45},vendors={248199}}, -- Formula: Enchant Weapon - Insight
      {item=249480,standing="Neutral",kind="recipe",soulbound=true,currency={3402,45},vendors={248199}}, -- Formula: Enchant Weapon - Recovery
      {item=249481,standing="Neutral",kind="recipe",soulbound=true,currency={3402,45},vendors={248199}}, -- Formula: Enchant Weapon - Revelation
      {item=249482,standing="Neutral",kind="recipe",soulbound=true,currency={3402,45},vendors={248199}}, -- Formula: Glimmering Staff
      {item=249483,standing="Neutral",kind="recipe",soulbound=true,currency={3402,45},vendors={248199}}, -- Formula: Soulstaff
      {item=249484,standing="Neutral",kind="recipe",soulbound=true,currency={3402,45},vendors={248199}}, -- Formula: Orb of Mystic Insight
      {item=249485,standing="Neutral",kind="recipe",soulbound=true,currency={3402,45},vendors={248199}}, -- Formula: Orb of Souls
      {item=249493,standing="Neutral",kind="recipe",soulbound=true,currency={3402,120},vendors={248199}}, -- Formula: Talons of Wrath
      {item=249494,standing="Neutral",kind="recipe",soulbound=true,currency={3402,120},vendors={248199}}, -- Formula: Libram of Invocation
      {item=249495,standing="Neutral",kind="recipe",soulbound=true,currency={3402,120},vendors={248199}}, -- Formula: Totem of Ancestral Protection
      {item=249496,standing="Neutral",kind="recipe",soulbound=true,currency={3402,120},vendors={248199}}, -- Formula: Enchant Necklace - Strength
      {item=249502,standing="Neutral",kind="recipe",soulbound=true,currency={3402,120},vendors={248199}}, -- Formula: Enchant Necklace - Spell Power
      {item=249503,standing="Neutral",kind="recipe",soulbound=true,currency={3402,120},vendors={248199}}, -- Formula: Enchant Necklace - Healing Power
      {item=249504,standing="Neutral",kind="recipe",soulbound=true,currency={3402,120},vendors={248199}}, -- Formula: Enchant Necklace - Agility
      {item=249505,standing="Neutral",kind="recipe",soulbound=true,currency={3402,120},vendors={248199}}, -- Formula: Enchant Necklace - Deflection
      {item=249506,standing="Neutral",kind="recipe",soulbound=true,currency={3402,120},vendors={248199}}, -- Formula: Radiant Staff
      {item=249507,standing="Neutral",kind="recipe",soulbound=true,currency={3402,120},vendors={248199}}, -- Formula: Dreamstaff
      {item=249508,standing="Neutral",kind="recipe",soulbound=true,currency={3402,120},vendors={248199}}, -- Formula: Truesilver Conduit
      {item=249509,standing="Neutral",kind="recipe",soulbound=true,currency={3402,120},vendors={248199}}, -- Formula: Twisting Essence Jar
      {item=249510,standing="Neutral",kind="recipe",soulbound=true,currency={3402,120},vendors={248199}}, -- Formula: Enchant Chest - Absorption
      {item=249525,standing="Neutral",kind="recipe",soulbound=true,currency={3402,240},vendors={248199}}, -- Formula: Enchant 2H Weapon - Mighty Spell Power
      {item=249526,standing="Neutral",kind="recipe",soulbound=true,currency={3402,240},vendors={248199}}, -- Formula: Enchant 2H Weapon - Mighty Healing Power
      {item=249529,standing="Neutral",kind="recipe",soulbound=true,currency={3402,240},vendors={248199}}, -- Formula: Idol of the Dream
      {item=249530,standing="Neutral",kind="recipe",soulbound=true,currency={3402,240},vendors={248199}}, -- Formula: Libram of Holy Alacrity
      {item=249532,standing="Neutral",kind="recipe",soulbound=true,currency={3402,240},vendors={248199}}, -- Formula: Totem of Thunder
      {item=249534,standing="Neutral",kind="recipe",soulbound=true,currency={3402,240},vendors={248199}}, -- Formula: Enchant Gloves - Arcane Power
      {item=249535,standing="Neutral",kind="recipe",soulbound=true,currency={3402,240},vendors={248199}}, -- Formula: Enchant Gloves - Natural Power
      {item=249536,standing="Neutral",kind="recipe",soulbound=true,currency={3402,240},vendors={248199}}, -- Formula: Enchant Gloves - Holy Power
      {item=249537,standing="Neutral",kind="recipe",soulbound=true,currency={3402,180},vendors={248199}}, -- Formula: Brilliant Wand
      {item=249538,standing="Neutral",kind="recipe",soulbound=true,currency={3402,240},vendors={248199}}, -- Formula: Enchant Bracer - Superior Intellect
      {item=249539,standing="Neutral",kind="recipe",soulbound=true,currency={3402,240},vendors={248199}}, -- Formula: Enchant Bracer - Superior Deflection
      {item=249885,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248198}}, -- Recipe: Venomous Smoothie
      {item=249886,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248198}}, -- Recipe: Slimy Smoothie
      {item=249887,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248198}}, -- Recipe: Mrrggl Smrrthle
      {item=249888,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={248198}}, -- Recipe: Calcified Smoothie
      {item=249889,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={248198}}, -- Recipe: Spicy Smoothie
      {item=249890,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={248198}}, -- Recipe: Wicked Smoothie
      {item=250364,standing="Neutral",kind="recipe",soulbound=true,currency={3402,180},vendors={248196}}, -- Recipe: Elixir of Cunning
      {item=250365,standing="Neutral",kind="recipe",soulbound=true,currency={3402,180},vendors={248196}}, -- Recipe: Elixir of the Phalanx
      {item=250367,standing="Neutral",kind="recipe",soulbound=true,currency={3402,45},vendors={248196}}, -- Recipe: Lesser Cleric's Elixir
      {item=250369,standing="Neutral",kind="recipe",soulbound=true,currency={3402,120},vendors={248196}}, -- Recipe: Greater Cleric's Elixir
      {item=250371,standing="Neutral",kind="recipe",soulbound=true,currency={3402,120},vendors={248196}}, -- Recipe: Elixir of Greater Fortitude
      {item=250372,standing="Neutral",kind="recipe",soulbound=true,currency={3402,180},vendors={248196}}, -- Recipe: Elixir of Wicked Regeneration
      {item=250373,standing="Neutral",kind="recipe",soulbound=true,currency={3402,180},vendors={248196}}, -- Recipe: Elixir of the Owl
      {item=250374,standing="Neutral",kind="recipe",soulbound=true,currency={3402,180},vendors={248196}}, -- Recipe: Elixir of Sages
      {item=250376,standing="Neutral",kind="recipe",soulbound=true,currency={3402,45},vendors={248196}}, -- Recipe: Lesser Mageblood Elixir
      {item=250377,standing="Neutral",kind="recipe",soulbound=true,currency={3402,120},vendors={248196}}, -- Recipe: Greater Mageblood Elixir
      {item=250378,standing="Neutral",kind="recipe",soulbound=true,currency={3402,45},vendors={248196}}, -- Recipe: Lesser Arcane Elixir
      {item=250379,standing="Neutral",kind="recipe",soulbound=true,currency={3402,180},vendors={248196}}, -- Recipe: Elixir of Nature Power
      {item=250381,standing="Neutral",kind="recipe",soulbound=true,currency={3402,45},vendors={248196}}, -- Recipe: Elixir of Lesser Spirit
      {item=250383,standing="Neutral",kind="recipe",soulbound=true,currency={3402,120},vendors={248196}}, -- Recipe: Elixir of Greater Spirit
      {item=250384,standing="Neutral",kind="recipe",soulbound=true,currency={3402,180},vendors={248196}}, -- Recipe: Elixir of the Whale
      {item=250386,standing="Neutral",kind="recipe",soulbound=true,currency={3402,180},vendors={248196}}, -- Recipe: Elixir of Ferocity
      {item=250387,standing="Neutral",kind="recipe",soulbound=true,currency={3402,240},vendors={248196}}, -- Recipe: Elixir of the Grizzly
      {item=250388,standing="Neutral",kind="recipe",soulbound=true,currency={3402,45},vendors={248196}}, -- Recipe: Elixir of Lesser Intellect
      {item=250978,standing="Neutral",kind="recipe",soulbound=true,currency={3402,45},vendors={248196}}, -- Recipe: Spellblasting Potion
      {item=250981,standing="Neutral",kind="recipe",soulbound=true,currency={3402,180},vendors={248196}}, -- Recipe: Major Spellblasting Potion
      {item=250984,standing="Neutral",kind="recipe",soulbound=true,currency={3402,45},vendors={248196}}, -- Recipe: Frenzy Potion
      {item=250987,standing="Neutral",kind="recipe",soulbound=true,currency={3402,240},vendors={248196}}, -- Recipe: Major Frenzy Potion
      {item=250990,standing="Neutral",kind="recipe",soulbound=true,currency={3402,45},vendors={248196}}, -- Recipe: Mender's Potion
      {item=250993,standing="Neutral",kind="recipe",soulbound=true,currency={3402,180},vendors={248196}}, -- Recipe: Major Mender's Potion
      {item=250994,standing="Neutral",kind="recipe",soulbound=true,currency={3402,180},vendors={248196}}, -- Recipe: Potion of Venomous Blood
      {item=250995,standing="Neutral",kind="recipe",soulbound=true,currency={3402,180},vendors={248196}}, -- Recipe: Caustic Smog Potion
      {item=250997,standing="Neutral",kind="recipe",soulbound=true,currency={3402,120},vendors={248196}}, -- Recipe: Dragonfire Potion
      {item=250998,standing="Neutral",kind="recipe",soulbound=true,currency={3402,180},vendors={248196}}, -- Recipe: Potion of Elemental Purging
      {item=251355,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248197}}, -- Plans: Veteran's Boots
      {item=251356,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248197}}, -- Plans: Guard's Boots
      {item=251357,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248197}}, -- Plans: Protector's Boots
      {item=251358,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248197}}, -- Plans: Acolyte's Boots
      {item=251359,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248197}}, -- Plans: Crusader's Boots
      {item=251360,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248197}}, -- Plans: Veteran's Gloves
      {item=251361,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248197}}, -- Plans: Guard's Gloves
      {item=251362,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248197}}, -- Plans: Protector's Gloves
      {item=251363,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248197}}, -- Plans: Acolyte's Gloves
      {item=251364,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248197}}, -- Plans: Crusader's Gloves
      {item=251365,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248197}}, -- Plans: Veteran's Chain Belt
      {item=251366,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248197}}, -- Plans: Guard's Chain Belt
      {item=251367,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248197}}, -- Plans: Protector's Chain Belt
      {item=251368,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248197}}, -- Plans: Acolyte's Chain Belt
      {item=251369,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248197}}, -- Plans: Crusader's Chain Belt
      {item=251370,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248197}}, -- Plans: Veteran's Silvered Chain Shirt
      {item=251371,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248197}}, -- Plans: Guard's Silvered Chain Shirt
      {item=251372,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248197}}, -- Plans: Protector's Silvered Chain Shirt
      {item=251373,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248197}}, -- Plans: Acolyte's Silvered Chain Shirt
      {item=251374,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248197}}, -- Plans: Crusader's Silvered Chain Shirt
      {item=251375,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248197}}, -- Plans: Veteran's Silvered Chain Leggings
      {item=251376,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248197}}, -- Plans: Guard's Silvered Chain Leggings
      {item=251377,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248197}}, -- Plans: Protector's Silvered Chain Leggings
      {item=251378,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248197}}, -- Plans: Acolyte's Silvered Chain Leggings
      {item=251379,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248197}}, -- Plans: Crusader's Silvered Chain Leggings
      {item=251380,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248197}}, -- Plans: Veteran's Silvered Chain Helm
      {item=251381,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248197}}, -- Plans: Guard's Silvered Chain Helm
      {item=251382,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248197}}, -- Plans: Protector's Silvered Chain Helm
      {item=251383,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248197}}, -- Plans: Acolyte's Silvered Chain Helm
      {item=251384,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248197}}, -- Plans: Crusader's Silvered Chain Helm
      {item=251413,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={248197}}, -- Plans: Officer's Sabatons
      {item=251414,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={248197}}, -- Plans: Sentinel's Sabatons
      {item=251415,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={248197}}, -- Plans: Warder's Sabatons
      {item=251416,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={248197}}, -- Plans: Prefect's Sabatons
      {item=251417,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={248197}}, -- Plans: Justicar's Sabatons
      {item=251418,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={248197}}, -- Plans: Officer's Gauntlet
      {item=251419,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={248197}}, -- Plans: Sentinel's Gauntlet
      {item=251420,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={248197}}, -- Plans: Warder's Gauntlet
      {item=251421,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={248197}}, -- Plans: Prefect's Gauntlet
      {item=251422,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={248197}}, -- Plans: Justicar's Gauntlet
      {item=251423,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={248197}}, -- Plans: Officer's Waistguard
      {item=251424,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={248197}}, -- Plans: Sentinel's Waistguard
      {item=251425,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={248197}}, -- Plans: Warder's Waistguard
      {item=251426,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={248197}}, -- Plans: Prefect's Waistguard
      {item=251427,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={248197}}, -- Plans: Justicar's Waistguard
      {item=251428,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={248197}}, -- Plans: Officer's Pauldrons
      {item=251429,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={248197}}, -- Plans: Sentinel's Pauldrons
      {item=251430,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={248197}}, -- Plans: Warder's Pauldrons
      {item=251431,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={248197}}, -- Plans: Prefect's Pauldrons
      {item=251432,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={248197}}, -- Plans: Justicar's Pauldrons
      {item=251433,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={248197}}, -- Plans: Officer's Wristguard
      {item=251434,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={248197}}, -- Plans: Sentinel's Wristguard
      {item=251435,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={248197}}, -- Plans: Warder's Wristguard
      {item=251436,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={248197}}, -- Plans: Prefect's Wristguard
      {item=251437,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={248197}}, -- Plans: Justicar's Wristguards
      {item=251447,standing="Neutral",kind="recipe",soulbound=true,currency={3402,120},vendors={248197}}, -- Plans: Enriched Thorium Breastplate
      {item=251448,standing="Neutral",kind="recipe",soulbound=true,currency={3402,120},vendors={248197}}, -- Plans: Enriched Thorium Leggings
      {item=251449,standing="Neutral",kind="recipe",soulbound=true,currency={3402,120},vendors={248197}}, -- Plans: Enriched Thorium Helm
      {item=251465,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={248197}}, -- Plans: Thorium Greatmace
      {item=251466,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={248197}}, -- Plans: Thorium Cestus
      {item=251471,standing="Neutral",kind="recipe",soulbound=true,currency={3402,120},vendors={248197}}, -- Plans: Legionite Glaive
      {item=252765,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248201}}, -- Pattern: Brawler's Leather Belt
      {item=252766,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248201}}, -- Pattern: Trapper's Leather Belt
      {item=252767,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248201}}, -- Pattern: Defender's Leather Belt
      {item=252768,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248201}}, -- Pattern: Totemic Leather Belt
      {item=252769,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248201}}, -- Pattern: Stormrider's Leather Belt
      {item=252770,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248201}}, -- Pattern: Wisdom's Leather Belt
      {item=252777,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248201}}, -- Pattern: Brawler's Leather Gloves
      {item=252778,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248201}}, -- Pattern: Trapper's Leather Gloves
      {item=252779,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248201}}, -- Pattern: Defender's Leather Gloves
      {item=252780,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248201}}, -- Pattern: Totemic Leather Gloves
      {item=252781,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248201}}, -- Pattern: Stormrider's Leather Gloves
      {item=252782,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248201}}, -- Pattern: Wisdom's Leather Gloves
      {item=252786,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248201}}, -- Pattern: Brawler's Leather Boots
      {item=252787,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248201}}, -- Pattern: Trapper's Leather Boots
      {item=252788,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248201}}, -- Pattern: Defender's Leather Boots
      {item=252789,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248201}}, -- Pattern: Totemic Leather Boots
      {item=252790,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248201}}, -- Pattern: Stormrider's Leather Boots
      {item=252791,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248201}}, -- Pattern: Wisdom's Leather Boots
      {item=252798,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248201}}, -- Pattern: Brawler's Leather Hood
      {item=252799,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248201}}, -- Pattern: Trapper's Leather Hood
      {item=252800,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248201}}, -- Pattern: Defender's Leather Hood
      {item=252801,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248201}}, -- Pattern: Totemic Leather Hood
      {item=252802,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248201}}, -- Pattern: Stormrider's Leather Hood
      {item=252803,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248201}}, -- Pattern: Wisdom's Leather Hood
      {item=252805,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248201}}, -- Pattern: Brawler's Leather Tunic
      {item=252806,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248201}}, -- Pattern: Trapper's Leather Tunic
      {item=252807,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248201}}, -- Pattern: Defender's Leather Tunic
      {item=252808,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248201}}, -- Pattern: Totemic Leather Tunic
      {item=252809,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248201}}, -- Pattern: Stormrider's Leather Tunic
      {item=252810,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248201}}, -- Pattern: Wisdom's Leather Tunic
      {item=252820,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248201}}, -- Pattern: Brawler's Leather Legguards
      {item=252821,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248201}}, -- Pattern: Trapper's Leather Legguards
      {item=252822,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248201}}, -- Pattern: Defender's Leather Kilt
      {item=252823,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248201}}, -- Pattern: Totemic Leather Leggings
      {item=252824,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248201}}, -- Pattern: Stormrider's Leather Kilt
      {item=252825,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248201}}, -- Pattern: Wisdom's Leather Leggings
      {item=252834,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={248201}}, -- Pattern: Forceful Thick Armor Kit
      {item=252836,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={248201}}, -- Pattern: Prowler's Leather Gloves
      {item=252837,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={248201}}, -- Pattern: Skulker's Leather Gloves
      {item=252838,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={248201}}, -- Pattern: Stalker's Leather Gloves
      {item=252839,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={248201}}, -- Pattern: Warden's Leather Gloves
      {item=252840,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={248201}}, -- Pattern: Skirmisher's Leather Gloves
      {item=252841,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={248201}}, -- Pattern: Skycaller's Leather Gloves
      {item=252842,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={248201}}, -- Pattern: Mender's Leather Gloves
      {item=252848,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={248201}}, -- Pattern: Prowler's Leather Shoulders
      {item=252849,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={248201}}, -- Pattern: Skulker's Leather Shoulder
      {item=252850,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={248201}}, -- Pattern: Warden's Leather Shoulders
      {item=252851,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={248201}}, -- Pattern: Skycaller's Leather Shoulders
      {item=252852,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={248201}}, -- Pattern: Mender's Leather Shoulders
      {item=252853,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={248201}}, -- Pattern: Prowler's Leather Bracers
      {item=252854,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={248201}}, -- Pattern: Skulker's Leather Bracers
      {item=252855,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={248201}}, -- Pattern: Warden's Leather Bracers
      {item=252856,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={248201}}, -- Pattern: Skycaller's Leather Bracers
      {item=252857,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={248201}}, -- Pattern: Mender's Leather Bracers
      {item=252860,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={248201}}, -- Pattern: Prowler's Leather Boots
      {item=252861,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={248201}}, -- Pattern: Skulker's Leather Boots
      {item=252862,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={248201}}, -- Pattern: Warden's Leather Boots
      {item=252863,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={248201}}, -- Pattern: Skycaller's Leather Boots
      {item=252864,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={248201}}, -- Pattern: Mender's Leather Boots
      {item=252872,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={248201}}, -- Pattern: Prowler's Leather Waistguard
      {item=252873,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={248201}}, -- Pattern: Skulker's Leather Waistguard
      {item=252874,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={248201}}, -- Pattern: Warden's Leather Waistguard
      {item=252875,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={248201}}, -- Pattern: Skycaller's Leather Waistguard
      {item=252876,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={248201}}, -- Pattern: Mender's Leather Waistguard
      {item=252900,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={248201}}, -- Pattern: Stalker's Mail Shoulders
      {item=252901,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={248201}}, -- Pattern: Skycaller's Mail Shoulders
      {item=252902,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={248201}}, -- Pattern: Skirmisher's Mail Shoulders
      {item=252903,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={248201}}, -- Pattern: Mender's Mail Shoulders
      {item=252904,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={248201}}, -- Pattern: Stalker's Mail Bracers
      {item=252905,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={248201}}, -- Pattern: Skycaller's Mail Bracers
      {item=252906,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={248201}}, -- Pattern: Skirmisher's Mail Bracers
      {item=252907,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={248201}}, -- Pattern: Mender's Mail Bracers
      {item=252910,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={248201}}, -- Pattern: Stalker's Mail Sabatons
      {item=252911,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={248201}}, -- Pattern: Skycaller's Mail Sabatons
      {item=252912,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={248201}}, -- Pattern: Skirmisher's Mail Sabatons
      {item=252913,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={248201}}, -- Pattern: Mender's Mail Sabatons
      {item=252922,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={248201}}, -- Pattern: Stalker's Mail Belt
      {item=252923,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={248201}}, -- Pattern: Skycaller's Mail Belt
      {item=252924,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={248201}}, -- Pattern: Skirmisher's Mail Belt
      {item=252925,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={248201}}, -- Pattern: Mender's Mail Belt
      {item=252941,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={248201}}, -- Pattern: Mystic Rugged Armor Kit
      {item=253890,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248202}}, -- Pattern: Pristine Boots
      {item=253892,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248202}}, -- Pattern: Silky Boots
      {item=253894,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248202}}, -- Pattern: Flame Boots
      {item=253896,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248202}}, -- Pattern: Shadow Boots
      {item=253898,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248202}}, -- Pattern: Pearly Boots
      {item=253900,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248202}}, -- Pattern: Shining Boots
      {item=253914,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248202}}, -- Pattern: Pristine Gloves
      {item=253916,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248202}}, -- Pattern: Silky Gloves
      {item=253918,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248202}}, -- Pattern: Flame Gloves
      {item=253920,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248202}}, -- Pattern: Shadow Gloves
      {item=253922,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248202}}, -- Pattern: Pearly Gloves
      {item=253924,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248202}}, -- Pattern: Shining Gloves
      {item=253926,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248202}}, -- Pattern: Pristine Sash
      {item=253928,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248202}}, -- Pattern: Silky Sash
      {item=253930,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248202}}, -- Pattern: Flame Sash
      {item=253932,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248202}}, -- Pattern: Shadow Sash
      {item=253934,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248202}}, -- Pattern: Pearly Sash
      {item=253936,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248202}}, -- Pattern: Shining Sash
      {item=253950,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248202}}, -- Pattern: Pristine Circlet
      {item=253952,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248202}}, -- Pattern: Silky Circlet
      {item=253954,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248202}}, -- Pattern: Flame Circlet
      {item=253956,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248202}}, -- Pattern: Shadow Circlet
      {item=253958,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248202}}, -- Pattern: Pearly Circlet
      {item=253960,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248202}}, -- Pattern: Shining Circlet
      {item=253962,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248202}}, -- Pattern: Pristine Gown
      {item=253964,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248202}}, -- Pattern: Silky Gown
      {item=253966,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248202}}, -- Pattern: Flame Gown
      {item=253968,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248202}}, -- Pattern: Shadow Gown
      {item=253970,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248202}}, -- Pattern: Pearly Gown
      {item=253972,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248202}}, -- Pattern: Shining Gown
      {item=253988,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248202}}, -- Pattern: Pristine Leggings
      {item=253990,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248202}}, -- Pattern: Silky Leggings
      {item=253992,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248202}}, -- Pattern: Flame Leggings
      {item=253994,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248202}}, -- Pattern: Shadow Leggings
      {item=253996,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248202}}, -- Pattern: Pearly Leggings
      {item=253998,standing="Neutral",kind="recipe",soulbound=true,currency={3402,30},vendors={248202}}, -- Pattern: Shining Leggings
      {item=254024,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={248202}}, -- Pattern: Frothing Handwraps
      {item=254026,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={248202}}, -- Pattern: Fiery Handwraps
      {item=254028,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={248202}}, -- Pattern: Black Handwraps
      {item=254030,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={248202}}, -- Pattern: Golden Handwraps
      {item=254032,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={248202}}, -- Pattern: Radiant Handwraps
      {item=254036,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={248202}}, -- Pattern: Mageweave Reagent Bag
      {item=254050,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={248202}}, -- Pattern: Nethergeld Shoulders
      {item=254052,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={248202}}, -- Pattern: Netherfroth Shoulders
      {item=254054,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={248202}}, -- Pattern: Netherflame Shoulders
      {item=254056,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={248202}}, -- Pattern: Netherpearl Shoulders
      {item=254058,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={248202}}, -- Pattern: Nethershine Shoulders
      {item=254060,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={248202}}, -- Pattern: Netherlight Shoulders
      {item=254062,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={248202}}, -- Pattern: Nethergeld Cuffs
      {item=254064,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={248202}}, -- Pattern: Netherfroth Cuffs
      {item=254066,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={248202}}, -- Pattern: Netherflame Cuffs
      {item=254068,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={248202}}, -- Pattern: Netherpearl Cuffs
      {item=254070,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={248202}}, -- Pattern: Nethershine Cuffs
      {item=254072,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={248202}}, -- Pattern: Netherlight Cuffs
      {item=254080,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={248202}}, -- Pattern: Runecloth Reagent Bag
      {item=254082,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={248202}}, -- Pattern: Gilded Waistcord
      {item=254084,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={248202}}, -- Pattern: Frothing Waistcord
      {item=254086,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={248202}}, -- Pattern: Fiery Waistcord
      {item=254088,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={248202}}, -- Pattern: Black Waistcord
      {item=254090,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={248202}}, -- Pattern: Golden Waistcord
      {item=254092,standing="Neutral",kind="recipe",soulbound=true,currency={3402,60},vendors={248202}}, -- Pattern: Radiant Waistcord
      {item=254108,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={248202}}, -- Pattern: Gilded Sandals
      {item=254110,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={248202}}, -- Pattern: Frothing Sandals
      {item=254112,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={248202}}, -- Pattern: Fiery Sandals
      {item=254114,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={248202}}, -- Pattern: Black Sandals
      {item=254116,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={248202}}, -- Pattern: Golden Sandals
      {item=254118,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={248202}}, -- Pattern: Radiant Sandals
      {item=264201,standing="Neutral",kind="recipe",soulbound=false,currency={3402,45},vendors={248200}}, -- Schematic: SAF-T Tabs
      {item=264202,standing="Neutral",kind="recipe",soulbound=false,currency={3402,45},vendors={248200}}, -- Schematic: SAF-T Dynamite
      {item=264203,standing="Neutral",kind="recipe",soulbound=false,currency={3402,45},vendors={248200}}, -- Schematic: SAF-T Copper Bomb
      {item=264204,standing="Neutral",kind="recipe",soulbound=false,currency={3402,45},vendors={248200}}, -- Schematic: EZ-Thro Wrap
      {item=264205,standing="Neutral",kind="recipe",soulbound=false,currency={3402,45},vendors={248200}}, -- Schematic: EZ-Thro Copper Bomb XL
      {item=264206,standing="Neutral",kind="recipe",soulbound=false,currency={3402,45},vendors={248200}}, -- Schematic: No Slip SAF-T Padding
      {item=264209,standing="Neutral",kind="recipe",soulbound=false,currency={3402,180},vendors={248200}}, -- Schematic: SAF-T Bell
      {item=264211,standing="Neutral",kind="recipe",soulbound=false,currency={3402,180},vendors={248200}}, -- Schematic: EZ-Thro Fireproof Fuse
      {item=264216,standing="Neutral",kind="recipe",soulbound=true,currency={3402,270},vendors={248200}}, -- Schematic: Emergency Field Cloak
      {item=264217,standing="Neutral",kind="recipe",soulbound=true,currency={3402,270},vendors={248200}}, -- Schematic: Compact Critter Carrier
      {item=264220,standing="Neutral",kind="recipe",soulbound=true,currency={3402,270},vendors={248200}}, -- Schematic: SAF-T Disposable Parachute
      {item=264221,standing="Neutral",kind="recipe",soulbound=true,currency={3402,270},vendors={248200}}, -- Schematic: Gnomish Army Knife
      {item=264222,standing="Neutral",kind="recipe",soulbound=true,currency={3402,270},vendors={248200}}, -- Schematic: Loot-A-Rang
      {item=264232,standing="Neutral",kind="recipe",soulbound=true,currency={3402,360},vendors={248200}}, -- Schematic: Ultrasafe Rechargeable Battery
      {item=264234,standing="Neutral",kind="recipe",soulbound=true,currency={3402,360},vendors={248200}}, -- Schematic: Gnomish Poultryizer
      {item=264235,standing="Neutral",kind="recipe",soulbound=true,currency={3402,360},vendors={248200}}, -- Schematic: Ultralight Goblin Glider
      {item=264237,standing="Neutral",kind="recipe",soulbound=true,currency={3402,360},vendors={248200}}, -- Schematic: Stealthman 52
      {item=274393,standing="Neutral",kind="recipe",soulbound=true,currency={3402,240},vendors={248199}}, -- Formula: Enchant Off Hand - Wisdom
      {item=274394,standing="Neutral",kind="recipe",soulbound=true,currency={3402,240},vendors={248199}}, -- Formula: Enchant 2H Weapon - Spellblasting
      {item=274398,standing="Neutral",kind="recipe",soulbound=true,currency={3402,240},vendors={248199}}, -- Formula: Enchant Gloves - Superior Strength
      {item=274399,standing="Neutral",kind="recipe",soulbound=true,currency={3402,240},vendors={248199}}, -- Formula: Enchant Cloak - Agility
      {item=274401,standing="Neutral",kind="recipe",soulbound=true,currency={3402,240},vendors={248199}}, -- Formula: Enchant Bracer - Greater Spellpower
      {item=280321,standing="Neutral",kind="recipe",soulbound=true,currency={3402,180},vendors={248200}}, -- Schematic: Whimsical Waistwrap
      {item=280322,standing="Neutral",kind="recipe",soulbound=true,currency={3402,180},vendors={248200}}, -- Schematic: Gizmo Girdle
      {item=280323,standing="Neutral",kind="recipe",soulbound=true,currency={3402,180},vendors={248200}}, -- Schematic: Clanking Cord
      {item=280325,standing="Neutral",kind="recipe",soulbound=true,currency={3402,180},vendors={248200}}, -- Schematic: Floppy Goggles
      {item=280326,standing="Neutral",kind="recipe",soulbound=true,currency={3402,180},vendors={248200}}, -- Schematic: Bent Goggles
      {item=280327,standing="Neutral",kind="recipe",soulbound=true,currency={3402,180},vendors={248200}}, -- Schematic: Stuckbutton Goggles
      {item=280328,standing="Neutral",kind="recipe",soulbound=true,currency={3402,180},vendors={248200}}, -- Schematic: Dented Goggles
      {item=284664,standing="Neutral",kind="other",soulbound=true,currency={3402,1500},vendors={256384}}, -- Packmule Treat
      {item=285285,standing="Neutral",kind="recipe",soulbound=true,currency={3402,45},vendors={248200}}, -- Schematic: Satchel of Copper Bombs
      {item=285286,standing="Neutral",kind="recipe",soulbound=true,currency={3402,180},vendors={248200}}, -- Schematic: Satchel of Bronze Bombs
      {item=285287,standing="Neutral",kind="recipe",soulbound=true,currency={3402,270},vendors={248200}}, -- Schematic: Satchel of Iron Bombs
      {item=285288,standing="Neutral",kind="recipe",soulbound=true,currency={3402,270},vendors={248200}}, -- Schematic: Satchel of Dark Iron Bombs
      {item=285291,standing="Neutral",kind="recipe",soulbound=true,currency={3402,90},vendors={248197}}, -- Plans: Arcanite Blacksmith Hammer
      {item=289560,standing="Neutral",kind="recipe",soulbound=false,currency={3402,180},vendors={248199}}, -- Formula: Enchant Boots - Speed
      {item=270887,standing="Honored",kind="other",soulbound=true,currency={3402,1200},vendors={256384}}, -- Advertising License Application
      {item=262764,standing="Exalted",kind="other",soulbound=true,currency={3402,200},vendors={256384}}, -- Durotar Supply and Logistics Tabard
    }},
    [2740] = {checked="2026-12-11",rewards={ -- Kirin Tor
      {item=276984,standing="Friendly",kind="recipe",soulbound=true,price=100000,vendors={32287}}, -- Plans: Azure Skyforged Helm
      {item=276985,standing="Friendly",kind="recipe",soulbound=true,price=100000,vendors={32287}}, -- Plans: Azure Skyforged Pauldrons
      {item=276986,standing="Friendly",kind="recipe",soulbound=true,price=100000,vendors={32287}}, -- Pattern: Azure Gustwoven Hood
      {item=276987,standing="Friendly",kind="recipe",soulbound=true,price=100000,vendors={32287}}, -- Pattern: Azure Gustwoven Spaulders
      {item=276988,standing="Friendly",kind="recipe",soulbound=true,price=100000,vendors={32287}}, -- Pattern: Azure Windraveled Cover
      {item=276989,standing="Friendly",kind="recipe",soulbound=true,price=100000,vendors={32287}}, -- Pattern: Azure Windraveled Drapes
      {item=276990,standing="Friendly",kind="recipe",soulbound=true,price=100000,vendors={32287}}, -- Pattern: Azure Stormsewn Cowl
      {item=276991,standing="Friendly",kind="recipe",soulbound=true,price=100000,vendors={32287}}, -- Pattern: Azure Stormsewn Epaulets
      {item=285327,standing="Exalted",kind="other",soulbound=true,price=250000,vendors={28776,32287}}, -- Kirin Tor Tabard
    }},
    [2758] = {checked="2026-12-09",rewards={ -- Nightclaw Druids
      {item=276929,standing="Friendly",kind="recipe",soulbound=true,price=950,vendors={254151}}, -- Plans: Cloudy Skyforged Wristguards
      {item=276930,standing="Friendly",kind="recipe",soulbound=true,price=1100,vendors={254151}}, -- Plans: Cloudy Skyforged Gauntlets
      {item=276931,standing="Friendly",kind="recipe",soulbound=true,price=950,vendors={254151}}, -- Plans: Cloudy Skyforged Chain
      {item=276933,standing="Friendly",kind="recipe",soulbound=true,price=1100,vendors={254151}}, -- Plans: Cloudy Skyforged Greaves
      {item=276935,standing="Friendly",kind="recipe",soulbound=true,price=950,vendors={254151}}, -- Pattern: Cloudy Gustwoven Bracers
      {item=276936,standing="Friendly",kind="recipe",soulbound=true,price=1100,vendors={254151}}, -- Pattern: Cloudy Gustwoven Gloves
      {item=276937,standing="Friendly",kind="recipe",soulbound=true,price=950,vendors={254151}}, -- Pattern: Cloudy Gustwoven Belt
      {item=276939,standing="Friendly",kind="recipe",soulbound=true,price=1100,vendors={254151}}, -- Pattern: Cloudy Gustwoven Boots
      {item=276941,standing="Friendly",kind="recipe",soulbound=true,price=950,vendors={254151}}, -- Pattern: Cloudy Windraveled Armguards
      {item=276942,standing="Friendly",kind="recipe",soulbound=true,price=1100,vendors={254151}}, -- Pattern: Cloudy Windraveled Mitts
      {item=276943,standing="Friendly",kind="recipe",soulbound=true,price=950,vendors={254151}}, -- Pattern: Cloudy Windraveled Strap
      {item=276945,standing="Friendly",kind="recipe",soulbound=true,price=1100,vendors={254151}}, -- Pattern: Cloudy Windraveled Footwraps
      {item=276947,standing="Friendly",kind="recipe",soulbound=true,price=950,vendors={254151}}, -- Pattern: Cloudy Stormsewn Cuffs
      {item=276948,standing="Friendly",kind="recipe",soulbound=true,price=1100,vendors={254151}}, -- Pattern: Cloudy Stormsewn Handwraps
      {item=276949,standing="Friendly",kind="recipe",soulbound=true,price=950,vendors={254151}}, -- Pattern: Cloudy Stormsewn Cord
      {item=276951,standing="Friendly",kind="recipe",soulbound=true,price=1100,vendors={254151}}, -- Pattern: Cloudy Stormsewn Shoes
      {item=276953,standing="Friendly",kind="recipe",soulbound=true,price=950,vendors={254151}}, -- Plans: Azure Skyforged Wristguards
      {item=276954,standing="Friendly",kind="recipe",soulbound=true,price=1100,vendors={254151}}, -- Plans: Azure Skyforged Gauntlets
      {item=276955,standing="Friendly",kind="recipe",soulbound=true,price=950,vendors={254151}}, -- Plans: Azure Skyforged Chain
      {item=276957,standing="Friendly",kind="recipe",soulbound=true,price=1100,vendors={254151}}, -- Plans: Azure Skyforged Greaves
      {item=276959,standing="Friendly",kind="recipe",soulbound=true,price=950,vendors={254151}}, -- Pattern: Azure Gustwoven Bracers
      {item=276960,standing="Friendly",kind="recipe",soulbound=true,price=1100,vendors={254151}}, -- Pattern: Azure Gustwoven Gloves
      {item=276961,standing="Friendly",kind="recipe",soulbound=true,price=950,vendors={254151}}, -- Pattern: Azure Gustwoven Belt
      {item=276963,standing="Friendly",kind="recipe",soulbound=true,price=1100,vendors={254151}}, -- Pattern: Azure Gustwoven Boots
      {item=276965,standing="Friendly",kind="recipe",soulbound=true,price=950,vendors={254151}}, -- Pattern: Azure Windraveled Armguards
      {item=276966,standing="Friendly",kind="recipe",soulbound=true,price=1100,vendors={254151}}, -- Pattern: Azure Windraveled Mitts
      {item=276967,standing="Friendly",kind="recipe",soulbound=true,price=950,vendors={254151}}, -- Pattern: Azure Windraveled Strap
      {item=276969,standing="Friendly",kind="recipe",soulbound=true,price=1100,vendors={254151}}, -- Pattern: Azure Windraveled Footwraps
      {item=276971,standing="Friendly",kind="recipe",soulbound=true,price=950,vendors={254151}}, -- Pattern: Azure Stormsewn Cuffs
      {item=276972,standing="Friendly",kind="recipe",soulbound=true,price=1100,vendors={254151}}, -- Pattern: Azure Stormsewn Handwraps
      {item=276973,standing="Friendly",kind="recipe",soulbound=true,price=950,vendors={254151}}, -- Pattern: Azure Stormsewn Cord
      {item=276975,standing="Friendly",kind="recipe",soulbound=true,price=1100,vendors={254151}}, -- Pattern: Azure Stormsewn Shoes
      {item=276928,standing="Honored",kind="recipe",soulbound=true,price=1250,vendors={254151}}, -- Plans: Cloudy Skyforged Chainmail
      {item=276932,standing="Honored",kind="recipe",soulbound=true,price=1250,vendors={254151}}, -- Plans: Cloudy Skyforged Legguards
      {item=276934,standing="Honored",kind="recipe",soulbound=true,price=1250,vendors={254151}}, -- Pattern: Cloudy Gustwoven Harness
      {item=276938,standing="Honored",kind="recipe",soulbound=true,price=1250,vendors={254151}}, -- Pattern: Cloudy Gustwoven Trousers
      {item=276940,standing="Honored",kind="recipe",soulbound=true,price=1250,vendors={254151}}, -- Pattern: Cloudy Windraveled Jerkin
      {item=276944,standing="Honored",kind="recipe",soulbound=true,price=1250,vendors={254151}}, -- Pattern: Cloudy Windraveled Pants
      {item=276946,standing="Honored",kind="recipe",soulbound=true,price=1250,vendors={254151}}, -- Pattern: Cloudy Stormsewn Vest
      {item=276950,standing="Honored",kind="recipe",soulbound=true,price=1250,vendors={254151}}, -- Pattern: Cloudy Stormsewn Leggings
      {item=276952,standing="Honored",kind="recipe",soulbound=true,price=1250,vendors={254151}}, -- Plans: Azure Skyforged Chainmail
      {item=276956,standing="Honored",kind="recipe",soulbound=true,price=1250,vendors={254151}}, -- Plans: Azure Skyforged Legguards
      {item=276958,standing="Honored",kind="recipe",soulbound=true,price=1250,vendors={254151}}, -- Pattern: Azure Gustwoven Harness
      {item=276962,standing="Honored",kind="recipe",soulbound=true,price=1250,vendors={254151}}, -- Pattern: Azure Gustwoven Trousers
      {item=276964,standing="Honored",kind="recipe",soulbound=true,price=1250,vendors={254151}}, -- Pattern: Azure Windraveled Jerkin
      {item=276968,standing="Honored",kind="recipe",soulbound=true,price=1250,vendors={254151}}, -- Pattern: Azure Windraveled Pants
      {item=276970,standing="Honored",kind="recipe",soulbound=true,price=1250,vendors={254151}}, -- Pattern: Azure Stormsewn Vest
      {item=276974,standing="Honored",kind="recipe",soulbound=true,price=1250,vendors={254151}}, -- Pattern: Azure Stormsewn Leggings
      {item=280347,standing="Revered",kind="other",soulbound=true,price=5000,vendors={254151}}, -- Shadowgale Squirrel
    }},
    [2787] = {checked="2026-12-11",rewards={ -- Earthen Ring
      {item=276976,standing="Friendly",kind="recipe",soulbound=true,price=100000,vendors={264078}}, -- Plans: Cloudy Skyforged Helm
      {item=276977,standing="Friendly",kind="recipe",soulbound=true,price=100000,vendors={264078}}, -- Plans: Cloudy Skyforged Pauldrons
      {item=276978,standing="Friendly",kind="recipe",soulbound=true,price=100000,vendors={264078}}, -- Pattern: Cloudy Gustwoven Hood
      {item=276979,standing="Friendly",kind="recipe",soulbound=true,price=100000,vendors={264078}}, -- Pattern: Cloudy Gustwoven Spaulders
      {item=276980,standing="Friendly",kind="recipe",soulbound=true,price=100000,vendors={264078}}, -- Pattern: Cloudy Windraveled Cover
      {item=276981,standing="Friendly",kind="recipe",soulbound=true,price=100000,vendors={264078}}, -- Pattern: Cloudy Windraveled Drapes
      {item=276982,standing="Friendly",kind="recipe",soulbound=true,price=100000,vendors={264078}}, -- Pattern: Cloudy Stormsewn Cowl
      {item=276983,standing="Friendly",kind="recipe",soulbound=true,price=100000,vendors={264078}}, -- Pattern: Cloudy Stormsewn Epaulets
    }},
  },
  currencies = {
    [3402] = "Merchant's Favor",
  },
  vendors = {
    [10618] = "Rivern Frostwind",
    [11557] = "Meilosh",
    [12944] = "Lokhtos Darkbargainer",
    [14921] = "Rin'wosho the Trader",
    [28776] = "Elizabeth Ross",
    [32287] = "Archmage Alvareaux",
    [248196] = "Apothecary Durelle",
    [248197] = "Gor'mak",
    [248198] = "Aza'bek",
    [248199] = "Beneris",
    [248200] = "Fizzlefuse",
    [248201] = "Pawani",
    [248202] = "Jim'bek",
    [253139] = "Gorhak",
    [253140] = "Molkar",
    [254151] = "Vayn Moongaze",
    [256384] = "Gishah",
    [256389] = "Tamelyn Aldridge",
    [256729] = "Nina Surefire",
    [256730] = "Stondry Darkhammer",
    [256731] = "Kalsey Sanden",
    [256732] = "Alynsia",
    [256733] = "Fritz Fizzle",
    [256734] = "Daniel Stitchsong",
    [256735] = "Mivin Shadowweave",
    [264078] = "Sutara Plainstalker",
    [265574] = "Winklespark",
    [265575] = "Gezzy Gunkgear",
    [265576] = "Rettrick",
    [265577] = "Zippie Fizzbolt",
  },
}
