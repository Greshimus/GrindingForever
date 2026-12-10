-- GF's repeatable quests by purpose (ADR 0004): kind, items asked, turn-in place, reputation (the smaller
-- amount where sources disagree) and the highest standing each turn-in still raises. Built offline by
-- GF's private build_repeatables.py from the quest database; do not edit by hand.
-- side: 0 both, 1 Alliance, 2 Horde. kind: reputation, currency, buff, experience.
local _, ns = ...

ns.RepeatableData = {
  version = 1,
  quests = {
    [308] = {kind="reputation",side=1,level=7,minLevel=1,items={{2686,1}},zone=1,turnIn={{npc=1373,name="Jarven Thunderbrew",map=1426,x=47.65,y=52.66}},rep={{47,25},{54,25}},upTo={[47]="Exalted",[54]="Exalted"}}, -- Distracting Jarven
    [708] = {kind="reputation",side=1,level=40,minLevel=30,items={{4613,1}},zone=3,turnIn={{npc=2092,name="Pilot Longbeard",map=1455,x=72.73,y=94.01}},xp=2350,money=5000,rep={{47,75}},upTo={[47]="Exalted"}}, -- The Black Box
    [822] = {kind="reputation",side=2,level=24,minLevel=11,items={{4898,5},{4897,1},{4896,1}},zone=17,turnIn={{npc=3292,name="Brewmaster Drohn",map=1413,x=62.26,y=38.39}},xp=975,rep={{76,50}},upTo={[76]="Exalted"}}, -- Chen's Empty Keg
    [889] = {kind="buff",side=2,level=20,minLevel=14,items={{5075,10}},zone=17,turnIn={{npc=3430,name="Mangletooth",map=1413,x=44.55,y=59.26}},buff="Spirit of the Wind"}, -- Spirit of the Wind
    [996] = {kind="experience",side=0,level=55,minLevel=48,items={{11516,2}},zone=361,turnIn={{object=174602,name="Corrupted Windblossom",map=1448,x=36.98,y=61.54}},xp=550}, -- Corrupted Windblossom
    [998] = {kind="experience",side=0,level=55,minLevel=48,items={{11516,2}},zone=361,turnIn={{object=174603,name="Corrupted Windblossom",map=1448,x=34.67,y=48.88}},xp=550}, -- Corrupted Windblossom
    [1127] = {kind="experience",side=0,level=44,minLevel=36,items={{4016,12}},zone=33,turnIn={{npc=2498,name="Crank Fizzlebub",map=1434,x=27.12,y=77.21}},xp=380}, -- Fool's Stout
    [1192] = {kind="experience",side=0,level=42,minLevel=29,items={{5833,4}},zone=400,turnIn={{npc=4630,name="Pozzik",map=1441,x=80.18,y=75.88}},money=600}, -- Indurium Ore
    [1423] = {kind="reputation",side=1,level=40,minLevel=30,items={{6172,1}},zone=8,turnIn={{npc=5393,name="Quartermaster Lungertz",map=1419,x=66.52,y=21.39}},rep={{72,25}},upTo={[72]="Exalted"}}, -- The Lost Supplies
    [1442] = {kind="experience",side=1,level=22,minLevel=20,items={{6995,1}},turnIn={{npc=3649,name="Thundris Windweaver",map=1439,x=37.4,y=40.13}},classes=2,races=5,xp=875}, -- Seeking the Kor Gem
    [1514] = {kind="experience",side=0,level=55,minLevel=48,items={{11516,2}},zone=361,turnIn={{object=174709,name="Corrupted Windblossom",map=1448,x=57.53,y=20}},xp=550}, -- Corrupted Windblossom
    [1655] = {kind="experience",side=1,level=22,minLevel=20,items={{6992,1}},turnIn={{npc=6241,name="Bailor Stonehand",map=1432,x=35.95,y=44.91}},classes=2,races=5,xp=440}, -- Bailor's Ore Shipment
    [1878] = {kind="reputation",side=0,level=44,minLevel=40,items={{8483,5}},zone=440,turnIn={{npc=7408,name="Spigot Operator Luglunket",map=1446,x=52.49,y=28.45}},xp=391,rep={{369,10}},upTo={[369]="Exalted"}}, -- Water Pouch Bounty
    [2522] = {kind="experience",side=0,level=55,minLevel=45,items={{8244,1}},zone=4,turnIn={{npc=7363,name="Kum'isha the Collector",map=1419,x=51.98,y=35.65}},xp=5650}, -- Kum'isha's Endeavors
    [2523] = {kind="buff",side=0,level=55,minLevel=48,items={{11516,2}},zone=361,turnIn={{object=164886,name="Corrupted Songflower",map=1448,x=52.94,y=88.95}},xp=550,buff="Songflower Serenade"}, -- Corrupted Songflower
    [2747] = {kind="reputation",side=0,level=60,minLevel=42,items={{8643,1}},zone=440,turnIn={{npc=7763,name="Curgle Cranklehop",map=1446,x=52.36,y=26.91}},rep={{69,10},{81,10}},upTo={[69]="Exalted",[81]="Exalted"}}, -- An Extraordinary Egg
    [2748] = {kind="reputation",side=0,level=60,minLevel=42,items={{8644,1}},zone=440,turnIn={{npc=7763,name="Curgle Cranklehop",map=1446,x=52.36,y=26.91}},rep={{69,10},{530,10}},upTo={[69]="Exalted",[530]="Exalted"}}, -- A Fine Egg
    [2749] = {kind="reputation",side=0,level=60,minLevel=42,items={{8645,1}},zone=440,turnIn={{npc=7763,name="Curgle Cranklehop",map=1446,x=52.36,y=26.91}},rep={{69,10},{81,10}},upTo={[69]="Exalted",[81]="Exalted"}}, -- An Ordinary Egg
    [2750] = {kind="reputation",side=0,level=47,minLevel=42,items={{8646,1}},zone=440,turnIn={{npc=7763,name="Curgle Cranklehop",map=1446,x=52.36,y=26.91}},money=900,rep={{69,10},{81,10}},upTo={[69]="Exalted",[81]="Exalted"}}, -- A Bad Egg
    [2878] = {kind="buff",side=0,level=55,minLevel=48,items={{11516,2}},zone=361,turnIn={{object=174594,name="Corrupted Songflower",map=1448,x=40.4,y=56.71}},xp=550,buff="Songflower Serenade"}, -- Corrupted Songflower
    [2881] = {kind="reputation",side=1,level=45,minLevel=40,items={{9259,5}},zone=47,turnIn={{npc=7884,name="Fraggar Thundermantle",map=1425,x=14.83,y=44.57}},xp=390,rep={{471,25}},upTo={[471]="Exalted"}}, -- Troll Necklace Bounty
    [3363] = {kind="buff",side=0,level=55,minLevel=48,items={{11516,2}},zone=361,turnIn={{object=174595,name="Corrupted Songflower",map=1448,x=63.91,y=6.09}},xp=550,buff="Songflower Serenade"}, -- Corrupted Songflower
    [3382] = {kind="experience",side=0,level=57,minLevel=48,items={},zone=16,turnIn={{npc=8380,name="Captain Vanessa Beltis",map=1447,x=53.07,y=87.78}},xp=6000,event="defend the crew"}, -- A Crew Under Fire
    [3792] = {kind="reputation",side=1,level=55,minLevel=47,items={{11040,5}},zone=1116,turnIn={{npc=7879,name="Quintis Jonespyre",map=1444,x=32.45,y=43.79}},xp=550,rep={{69,25}},upTo={[69]="Exalted"}}, -- Morrowgrain to Feathermoon Stronghold
    [3803] = {kind="reputation",side=1,level=55,minLevel=47,items={{11040,10}},zone=1657,turnIn={{npc=4217,name="Mathrengyl Bearwalker",map=1457,x=35.37,y=8.4}},xp=4200,rep={{69,50}},upTo={[69]="Exalted"}}, -- Morrowgrain to Darnassus
    [3804] = {kind="reputation",side=2,level=55,minLevel=47,items={{11040,10}},zone=1638,turnIn={{npc=9087,name="Bashana Runetotem",map=1456,x=71.06,y=34.19}},xp=550,rep={{81,50}},upTo={[81]="Exalted"}}, -- Morrowgrain to Thunder Bluff
    [3861] = {kind="experience",side=1,level=1,minLevel=1,items={{11109,1}},turnIn={{npc=620,name="Chicken",map=1413,x=60.76,y=55.49},{npc=620,name="Chicken",map=1413,x=61.29,y=53.53},{npc=620,name="Chicken",map=1413,x=61.63,y=23.74},{npc=620,name="Chicken",map=1413,x=61.63,y=24.27},{npc=620,name="Chicken",map=1413,x=61.69,y=53.32},{npc=620,name="Chicken",map=1413,x=61.73,y=23.75},{npc=620,name="Chicken",map=1413,x=61.76,y=53.64},{npc=620,name="Chicken",map=1413,x=61.77,y=23.89}},xp=10}, -- CLUCK!
    [4113] = {kind="buff",side=0,level=55,minLevel=48,items={{11516,2}},zone=361,turnIn={{object=174596,name="Corrupted Songflower",map=1448,x=55.8,y=10.44}},xp=550,buff="Songflower Serenade"}, -- Corrupted Songflower
    [4114] = {kind="buff",side=0,level=55,minLevel=48,items={{11516,2}},zone=361,turnIn={{object=174597,name="Corrupted Songflower",map=1448,x=62.85,y=21.8}},xp=550,buff="Songflower Serenade"}, -- Corrupted Songflower
    [4115] = {kind="experience",side=0,level=55,minLevel=48,items={{11516,2}},zone=361,turnIn={{object=173327,name="Corrupted Windblossom",map=1448,x=44.78,y=41.74}},xp=550}, -- Corrupted Windblossom
    [4116] = {kind="buff",side=0,level=55,minLevel=48,items={{11516,2}},zone=361,turnIn={{object=174598,name="Corrupted Songflower",map=1448,x=50.58,y=13.91}},xp=550,buff="Songflower Serenade"}, -- Corrupted Songflower
    [4117] = {kind="experience",side=0,level=55,minLevel=48,items={{11516,3}},zone=361,turnIn={{object=164888,name="Corrupted Whipper Root",map=1448,x=45.19,y=21.6}},xp=550}, -- Corrupted Whipper Root
    [4118] = {kind="buff",side=0,level=55,minLevel=48,items={{11516,2}},zone=361,turnIn={{object=174712,name="Corrupted Songflower",map=1448,x=56.01,y=10.67}},xp=550,buff="Songflower Serenade"}, -- Corrupted Songflower
    [4119] = {kind="experience",side=0,level=55,minLevel=48,items={{11516,4}},zone=361,turnIn={{object=164885,name="Corrupted Night Dragon",map=1448,x=52.45,y=86.14}},xp=550}, -- Corrupted Night Dragon
    [4221] = {kind="experience",side=0,level=55,minLevel=48,items={{11516,2}},zone=361,turnIn={{object=174599,name="Corrupted Windblossom",map=1448,x=55.22,y=23.48}},xp=550}, -- Corrupted Windblossom
    [4222] = {kind="experience",side=0,level=55,minLevel=48,items={{11516,2}},zone=361,turnIn={{object=174600,name="Corrupted Windblossom",map=1448,x=39.08,y=22.48}},xp=550}, -- Corrupted Windblossom
    [4343] = {kind="experience",side=0,level=55,minLevel=48,items={{11516,2}},zone=361,turnIn={{object=164887,name="Corrupted Windblossom",map=1448,x=50,y=80}},xp=550}, -- Corrupted Windblossom
    [4401] = {kind="buff",side=0,level=55,minLevel=48,items={{11516,2}},zone=361,turnIn={{object=174713,name="Corrupted Songflower",map=1448,x=63.78,y=6.91}},xp=550,buff="Songflower Serenade"}, -- Corrupted Songflower
    [4403] = {kind="experience",side=0,level=55,minLevel=48,items={{11516,2}},zone=361,turnIn={{object=174601,name="Corrupted Windblossom",map=1448,x=45.2,y=18.54}},xp=550}, -- Corrupted Windblossom
    [4443] = {kind="experience",side=0,level=55,minLevel=48,items={{11516,3}},zone=361,turnIn={{object=173284,name="Corrupted Whipper Root",map=1448,x=50.59,y=18.26}},xp=550}, -- Corrupted Whipper Root
    [4444] = {kind="experience",side=0,level=55,minLevel=48,items={{11516,3}},zone=361,turnIn={{object=174605,name="Corrupted Whipper Root",map=1448,x=49.42,y=12.17}},xp=550}, -- Corrupted Whipper Root
    [4445] = {kind="experience",side=0,level=55,minLevel=48,items={{11516,3}},zone=361,turnIn={{object=174606,name="Corrupted Whipper Root",map=1448,x=40.56,y=20.35}},xp=550}, -- Corrupted Whipper Root
    [4446] = {kind="experience",side=0,level=55,minLevel=48,items={{11516,3}},zone=361,turnIn={{object=174607,name="Corrupted Whipper Root",map=1448,x=50.61,y=18.24}},xp=550}, -- Corrupted Whipper Root
    [4447] = {kind="experience",side=0,level=55,minLevel=48,items={{11516,4}},zone=361,turnIn={{object=173324,name="Corrupted Night Dragon",map=1448,x=49,y=87.47}},xp=550}, -- Corrupted Night Dragon
    [4448] = {kind="experience",side=0,level=55,minLevel=48,items={{11516,4}},zone=361,turnIn={{object=174608,name="Corrupted Night Dragon",map=1448,x=42.94,y=14.03}},xp=550}, -- Corrupted Night Dragon
    [4461] = {kind="experience",side=0,level=55,minLevel=48,items={{11516,3}},zone=361,turnIn={{object=174686,name="Corrupted Whipper Root",map=1448,x=49.58,y=12.09}},xp=550}, -- Corrupted Whipper Root
    [4462] = {kind="experience",side=0,level=55,minLevel=48,items={{11516,4}},zone=361,turnIn={{object=174684,name="Corrupted Night Dragon",map=1448,x=35.23,y=59.12}},xp=550}, -- Corrupted Night Dragon
    [4464] = {kind="buff",side=0,level=55,minLevel=48,items={{11516,2}},zone=361,turnIn={{object=171942,name="Corrupted Songflower",map=1448,x=48.51,y=76.73}},xp=550,buff="Songflower Serenade"}, -- Corrupted Songflower
    [4465] = {kind="buff",side=0,level=55,minLevel=48,items={{11516,2}},zone=361,turnIn={{object=171939,name="Corrupted Songflower",map=1448,x=46.2,y=85.48}},xp=550,buff="Songflower Serenade"}, -- Corrupted Songflower
    [4466] = {kind="experience",side=0,level=55,minLevel=48,items={{11516,2}},zone=361,turnIn={{object=174604,name="Corrupted Windblossom",map=1448,x=44.77,y=41.58}},xp=550}, -- Corrupted Windblossom
    [4467] = {kind="experience",side=0,level=55,minLevel=48,items={{11516,2}},zone=361,turnIn={{object=174708,name="Corrupted Windblossom",map=1448,x=54.99,y=22.57}},xp=550}, -- Corrupted Windblossom
    [4970] = {kind="reputation",side=1,level=60,minLevel=58,items={{12622,5},{12623,5}},zone=618,turnIn={{npc=10618,name="Rivern Frostwind",map=1452,x=49.94,y=9.84}},rep={{589,50}},upTo={[589]="Exalted"}}, -- Frostsaber Provisions
    [4973] = {kind="experience",side=0,level=56,minLevel=53,items={{12638,5}},zone=28,turnIn={{npc=10667,name="Chromie",map=1422,x=39.46,y=66.76}},xp=575}, -- Counting Out Time
    [5042] = {kind="buff",side=2,level=20,minLevel=14,items={{5075,4}},zone=17,turnIn={{npc=3430,name="Mangletooth",map=1413,x=44.55,y=59.26}},buff="Agamaggan's Strength"}, -- Agamaggan's Strength
    [5043] = {kind="buff",side=2,level=20,minLevel=14,items={{5075,4}},zone=17,turnIn={{npc=3430,name="Mangletooth",map=1413,x=44.55,y=59.26}},buff="Agamaggan's Agility"}, -- Agamaggan's Agility
    [5044] = {kind="buff",side=2,level=20,minLevel=14,items={{5075,4}},zone=17,turnIn={{npc=3430,name="Mangletooth",map=1413,x=44.55,y=59.26}},buff="Wisdom of Agamaggan"}, -- Wisdom of Agamaggan
    [5045] = {kind="buff",side=2,level=20,minLevel=14,items={{5075,4}},zone=17,turnIn={{npc=3430,name="Mangletooth",map=1413,x=44.55,y=59.26}},buff="Rising Spirit"}, -- Rising Spirit
    [5046] = {kind="buff",side=2,level=20,minLevel=14,items={{5075,4}},zone=17,turnIn={{npc=3430,name="Mangletooth",map=1413,x=44.55,y=59.26}},buff="Razorhide"}, -- Razorhide
    [5421] = {kind="experience",side=2,level=25,minLevel=25,items={{13545,5}},zone=405,turnIn={{npc=11317,name="Jinar'Zillen",map=1443,x=22.45,y=73.12}},money=5500}, -- Fish in a Bucket
    [5519] = {kind="reputation",side=0,level=60,minLevel=56,items={{14048,4},{8170,8},{14341,2},{18240,1}},zone=2557,turnIn={},rep={{21,50},{169,50},{369,50},{470,50},{577,50}},upTo={[21]="Exalted",[169]="Exalted",[369]="Exalted",[470]="Exalted",[577]="Exalted"}}, -- The Gordok Ogre Suit
    [6642] = {kind="reputation",side=0,level=60,minLevel=60,items={{11370,10}},zone=2717,turnIn={},rep={{59,50}},upTo={[59]="Exalted"},fromStanding={59,"Neutral"}}, -- Favor Amongst the Brotherhood, Dark Iron Ore
    [6643] = {kind="reputation",side=0,level=60,minLevel=60,items={{17010,1}},zone=2717,turnIn={},rep={{59,200}},upTo={[59]="Exalted"},fromStanding={59,"Neutral"}}, -- Favor Amongst the Brotherhood, Fiery Core
    [6644] = {kind="reputation",side=0,level=60,minLevel=60,items={{17011,1}},zone=2717,turnIn={},rep={{59,200}},upTo={[59]="Exalted"},fromStanding={59,"Neutral"}}, -- Favor Amongst the Brotherhood, Lava Core
    [6645] = {kind="reputation",side=0,level=60,minLevel=60,items={{17012,2}},zone=2717,turnIn={},rep={{59,150}},upTo={[59]="Exalted"},fromStanding={59,"Neutral"}}, -- Favor Amongst the Brotherhood, Core Leather
    [6646] = {kind="reputation",side=0,level=60,minLevel=60,items={{11382,1}},zone=2717,turnIn={},rep={{59,200}},upTo={[59]="Exalted"},fromStanding={59,"Neutral"}}, -- Favor Amongst the Brotherhood, Blood of the Mountain
    [6701] = {kind="reputation",side=0,level=60,minLevel=24,items={{17124,1}},turnIn={{npc=6766,name="Ravenholdt Guard",map=1416,x=81.45,y=76.86},{npc=6766,name="Ravenholdt Guard",map=1416,x=81.98,y=78.09},{npc=6766,name="Ravenholdt Guard",map=1416,x=82.41,y=73.83},{npc=6766,name="Ravenholdt Guard",map=1416,x=84.53,y=79.38},{npc=6766,name="Ravenholdt Guard",map=1416,x=84.59,y=78.71},{npc=6766,name="Ravenholdt Guard",map=1416,x=85.27,y=79.56},{npc=6766,name="Ravenholdt Guard",map=1416,x=85.58,y=79.11},{npc=6766,name="Ravenholdt Guard",map=1424,x=77.24,y=20.1}},classes=8,rep={{349,100}},upTo={[349]="Friendly"},fromStanding={349,"Neutral"},untilStanding={349,"Friendly"}}, -- Syndicate Emblems
    [7429] = {kind="reputation",side=0,level=60,minLevel=57,items={{18250,1}},zone=2557,turnIn={},rep={{169,150}},upTo={[169]="Exalted"}}, -- Free Knot!
    [7483] = {kind="reputation",side=0,level=60,minLevel=58,items={{18332,1},{18335,1},{14344,2},{12938,2}},zone=2557,turnIn={},rep={{809,200}},upTo={[809]="Exalted"}}, -- Libram of Rapidity
    [7484] = {kind="reputation",side=0,level=60,minLevel=58,items={{18333,1},{18335,1},{14344,4},{12753,2}},zone=2557,turnIn={},rep={{809,200}},upTo={[809]="Exalted"}}, -- Libram of Focus
    [7485] = {kind="reputation",side=0,level=60,minLevel=58,items={{18334,1},{18335,1},{14344,2},{12735,1}},zone=2557,turnIn={},rep={{809,200}},upTo={[809]="Exalted"}}, -- Libram of Protection
    [7509] = {kind="reputation",side=0,level=60,minLevel=60,items={{18492,1}},zone=2159,turnIn={},classes=3,xp=9950,rep={{809,200}},upTo={[809]="Exalted"}}, -- The Forging of Quel'Serrar
    [7604] = {kind="reputation",side=0,level=60,minLevel=60,items={{17203,1}},zone=1584,turnIn={},rep={{59,200}},upTo={[59]="Exalted"}}, -- A Binding Contract
    [7645] = {kind="experience",side=1,level=60,minLevel=60,items={{13724,20}},turnIn={{npc=2357,name="Merideth Carlson",map=1424,x=52.19,y=55.48}},classes=2,races=5,xp=650}, -- Manna-Enriched Horse Feed
    [7725] = {kind="reputation",side=0,level=55,minLevel=45,items={{18956,10}},zone=357,turnIn={{npc=14637,name="Zorbin Fandazzle",map=1444,x=44.81,y=43.42}},xp=550,money=2100,rep={{21,25},{169,25},{369,25},{470,25},{577,25}},upTo={[21]="Exalted",[169]="Exalted",[369]="Exalted",[470]="Exalted",[577]="Exalted"}}, -- Again With the Zapped Giants
    [7726] = {kind="reputation",side=0,level=55,minLevel=45,items={{18958,6}},zone=357,turnIn={{npc=14637,name="Zorbin Fandazzle",map=1444,x=44.81,y=43.42}},xp=550,money=2100,rep={{21,25},{169,25},{369,25},{470,25},{577,25}},upTo={[21]="Exalted",[169]="Exalted",[369]="Exalted",[470]="Exalted",[577]="Exalted"}}, -- Refuel for the Zapping
    [7735] = {kind="reputation",side=1,level=48,minLevel=40,items={{18969,1}},zone=357,turnIn={{npc=7852,name="Pratt McGrubben",map=1444,x=30.63,y=42.71}},xp=2200,money=7000,rep={{69,100}},upTo={[69]="Exalted"}}, -- Pristine Yeti Hide
    [7736] = {kind="reputation",side=0,level=60,minLevel=45,items={{18944,2},{3356,4},{3857,1}},zone=51,turnIn={{npc=14624,name="Master Smith Burninate",map=1427,x=38.8,y=28.51}},rep={{59,25}},upTo={[59]="Friendly"},fromStanding={59,"Neutral"},untilStanding={59,"Friendly"}}, -- Restoring Fiery Flux Supplies via Kingsblood
    [7737] = {kind="reputation",side=0,level=60,minLevel=45,items={{18945,4}},zone=51,turnIn={{npc=14624,name="Master Smith Burninate",map=1427,x=38.8,y=28.51}},rep={{59,25}},upTo={[59]="Honored"},fromStanding={59,"Friendly"},untilStanding={59,"Honored"}}, -- Gaining Acceptance
    [7738] = {kind="reputation",side=2,level=48,minLevel=40,items={{18972,1}},zone=357,turnIn={{npc=7854,name="Jangdor Swiftstrider",map=1444,x=74.43,y=42.91}},xp=440,money=700,rep={{81,100}},upTo={[81]="Exalted"}}, -- Perfect Yeti Hide
    [7796] = {kind="reputation",side=1,level=60,minLevel=50,items={{14047,20}},zone=1519,turnIn={{npc=14722,name="Clavicus Knavingham",map=1453,x=53.93,y=81.69}},rep={{72,50}},upTo={[72]="Exalted"}}, -- Additional Runecloth
    [7801] = {kind="reputation",side=1,level=60,minLevel=50,items={{14047,20}},zone=1657,turnIn={{npc=14725,name="Raedon Duskstriker",map=1457,x=64.02,y=23}},rep={{69,50}},upTo={[69]="Exalted"}}, -- Additional Runecloth
    [7806] = {kind="reputation",side=1,level=60,minLevel=50,items={{14047,20}},zone=1537,turnIn={{npc=14723,name="Mistina Steelshield",map=1455,x=43.22,y=31.57}},rep={{47,50}},upTo={[47]="Exalted"}}, -- Additional Runecloth
    [7812] = {kind="reputation",side=1,level=60,minLevel=50,items={{14047,20}},zone=1537,turnIn={{npc=14724,name="Bubulo Acerbus",map=1455,x=74.09,y=48.22}},rep={{54,50}},upTo={[54]="Exalted"}}, -- Additional Runecloth
    [7819] = {kind="reputation",side=2,level=60,minLevel=50,items={{14047,20}},zone=1497,turnIn={{npc=14729,name="Ralston Farnsley",map=1458,x=71.66,y=29.23}},rep={{68,50}},upTo={[68]="Exalted"}}, -- Additional Runecloth
    [7825] = {kind="reputation",side=2,level=60,minLevel=50,items={{14047,20}},zone=1638,turnIn={{npc=14728,name="Rumstag Proudstrider",map=1456,x=43.05,y=42.72}},rep={{81,50}},upTo={[81]="Exalted"}}, -- Additional Runecloth
    [7832] = {kind="reputation",side=2,level=60,minLevel=50,items={{14047,20}},zone=1637,turnIn={{npc=14726,name="Rashona Straglash",map=1454,x=63.6,y=51.23}},rep={{76,50}},upTo={[76]="Exalted"}}, -- Additional Runecloth
    [7837] = {kind="reputation",side=2,level=60,minLevel=50,items={{14047,20}},zone=1637,turnIn={{npc=14727,name="Vehena",map=1454,x=37.7,y=87.9}},rep={{530,50}},upTo={[530]="Exalted"}}, -- Additional Runecloth
    [8184] = {kind="reputation",side=0,level=60,minLevel=58,items={{22637,1},{19813,1}},zone=1977,turnIn={},classes=1,rep={{270,100}},upTo={[270]="Exalted"},fromStanding={270,"Friendly"}}, -- Presence of Might
    [8185] = {kind="reputation",side=1,level=60,minLevel=58,items={{22637,1},{19815,1}},zone=1977,turnIn={},classes=2,races=5,rep={{270,100}},upTo={[270]="Exalted"},fromStanding={270,"Friendly"}}, -- Syncretist's Sigil
    [8186] = {kind="reputation",side=0,level=60,minLevel=58,items={{22637,1},{19814,1}},zone=1977,turnIn={},classes=8,rep={{270,100}},upTo={[270]="Exalted"},fromStanding={270,"Friendly"}}, -- Death's Embrace
    [8187] = {kind="reputation",side=0,level=60,minLevel=58,items={{22637,1},{19816,1}},zone=1977,turnIn={},classes=4,races=12884902063,rep={{270,100}},upTo={[270]="Exalted"},fromStanding={270,"Friendly"}}, -- Falcon's Call
    [8188] = {kind="reputation",side=2,level=60,minLevel=58,items={{22637,1},{19817,1}},zone=1977,turnIn={},classes=64,races=8589934754,rep={{270,100}},upTo={[270]="Exalted"},fromStanding={270,"Friendly"}}, -- Vodouisant's Vigilant Embrace
    [8189] = {kind="reputation",side=0,level=60,minLevel=58,items={{22637,1},{19818,1}},zone=1977,turnIn={},classes=128,races=4294967507,rep={{270,100}},upTo={[270]="Exalted"},fromStanding={270,"Friendly"}}, -- Presence of Sight
    [8190] = {kind="reputation",side=0,level=60,minLevel=58,items={{22637,1},{19819,1}},zone=1977,turnIn={},classes=256,races=211,rep={{270,100}},upTo={[270]="Exalted"},fromStanding={270,"Friendly"}}, -- Hoodoo Hex
    [8191] = {kind="reputation",side=0,level=60,minLevel=58,items={{22637,1},{19820,1}},zone=1977,turnIn={},classes=16,races=221,rep={{270,100}},upTo={[270]="Exalted"},fromStanding={270,"Friendly"}}, -- Prophetic Aura
    [8192] = {kind="reputation",side=0,level=60,minLevel=58,items={{22637,1},{19821,1}},zone=1977,turnIn={},classes=1024,races=12884901928,rep={{270,100}},upTo={[270]="Exalted"},fromStanding={270,"Friendly"}}, -- Animist's Caress
    [8195] = {kind="currency",side=0,level=60,minLevel=58,items={{19698,1},{19699,1},{19700,1}},zone=1977,turnIn={{npc=15070,name="Vinchaxa",map=1434,x=14.5,y=15.83}},rep={{270,25}},upTo={[270]="Exalted"},currency="Zandalar Honor Token"}, -- Zulian, Razzashi, and Hakkari Coins
    [8238] = {kind="currency",side=0,level=60,minLevel=58,items={{19701,1},{19702,1},{19703,1}},zone=1977,turnIn={{npc=15070,name="Vinchaxa",map=1434,x=14.5,y=15.83}},rep={{270,25}},upTo={[270]="Exalted"},currency="Zandalar Honor Token"}, -- Gurubashi, Vilebranch, and Witherbark Coins
    [8239] = {kind="currency",side=0,level=60,minLevel=58,items={{19704,1},{19705,1},{19706,1}},zone=1977,turnIn={{npc=15070,name="Vinchaxa",map=1434,x=14.5,y=15.83}},rep={{270,25}},upTo={[270]="Exalted"},currency="Zandalar Honor Token"}, -- Sandfury, Skullsplitter, and Bloodscalp Coins
    [8241] = {kind="reputation",side=0,level=60,minLevel=45,items={{18944,2},{3575,4},{3857,1}},zone=51,turnIn={{npc=14624,name="Master Smith Burninate",map=1427,x=38.8,y=28.51}},rep={{59,25}},upTo={[59]="Friendly"},fromStanding={59,"Neutral"},untilStanding={59,"Friendly"}}, -- Restoring Fiery Flux Supplies via Iron
    [8242] = {kind="reputation",side=0,level=60,minLevel=45,items={{18944,2},{4234,10},{3857,1}},zone=51,turnIn={{npc=14624,name="Master Smith Burninate",map=1427,x=38.8,y=28.51}},rep={{59,25}},upTo={[59]="Friendly"},fromStanding={59,"Neutral"},untilStanding={59,"Friendly"}}, -- Restoring Fiery Flux Supplies via Heavy Leather
    [8243] = {kind="reputation",side=0,level=60,minLevel=58,items={{19858,1}},zone=1977,turnIn={{npc=14921,name="Rin'wosho the Trader",map=1434,x=15.07,y=16}},rep={{270,50}},upTo={[270]="Exalted"},fromStanding={270,"Revered"}}, -- Zanza's Potent Potables
    [8249] = {kind="reputation",side=0,level=60,minLevel=50,items={{16885,5}},turnIn={{npc=6707,name="Fahrad",map=1416,x=84.45,y=80.32}},rep={{70,-250},{349,50}},upTo={[349]="Exalted"}}, -- Junkboxes Needed
    [8324] = {kind="experience",side=0,level=59,minLevel=54,items={{20404,10}},zone=1377,turnIn={{npc=15194,name="Hermit Ortell",map=1451,x=67.19,y=69.76}},money=4500}, -- Still Believing
    [8333] = {kind="experience",side=0,level=60,minLevel=60,items={{14344,1},{20513,3}},zone=1377,turnIn={{npc=15282,name="Aurel Goldleaf",map=1451,x=51.96,y=38.16}},xp=6600,fromStanding={609,"Friendly"}}, -- Medallion of Station
    [8466] = {kind="reputation",side=0,level=55,minLevel=45,items={{21377,5}},zone=361,turnIn={{npc=11554,name="Grazle",map=1448,x=50.93,y=85.01}},xp=550,rep={{576,50}},upTo={[576]="Exalted"}}, -- Feathers for Grazle
    [8467] = {kind="reputation",side=0,level=55,minLevel=45,items={{21377,5}},zone=361,turnIn={{npc=15395,name="Nafien",map=1448,x=64.77,y=8.13}},xp=550,rep={{576,50}},upTo={[576]="Exalted"}}, -- Feathers for Nafien
    [8469] = {kind="reputation",side=0,level=56,minLevel=50,items={{21383,5}},zone=361,turnIn={{npc=11556,name="Salfa",map=1452,x=27.73,y=34.5}},xp=575,rep={{576,50}},upTo={[576]="Exalted"}}, -- Beads for Salfa
    [9208] = {kind="reputation",side=0,level=60,minLevel=60,items={{18331,1}},zone=1977,turnIn={},rep={{270,200}},upTo={[270]="Exalted"},fromStanding={270,"Honored"}}, -- The Savage Guard - Arcanum of Protection
    [9209] = {kind="reputation",side=0,level=60,minLevel=60,items={{18329,1}},zone=1977,turnIn={},rep={{270,200}},upTo={[270]="Exalted"},fromStanding={270,"Honored"}}, -- The Savage Guard - Arcanum of Rapidity
    [9210] = {kind="reputation",side=0,level=60,minLevel=60,items={{18330,1}},zone=1977,turnIn={},rep={{270,200}},upTo={[270]="Exalted"},fromStanding={270,"Honored"}}, -- The Savage Guard - Arcanum of Focus
    [9259] = {kind="reputation",side=0,level=60,minLevel=30,items={{4306,40},{2604,4}},zone=33,turnIn={{npc=16399,name="Bloodsail Traitor",map=1434,x=31.78,y=70.89}},rep={{21,499},{87,-500}},upTo={[21]="Neutral"},untilStanding={21,"Neutral"}}, -- Traitor to the Bloodsail
    [9266] = {kind="reputation",side=0,level=60,minLevel=40,items={{14047,40},{3857,4}},zone=618,turnIn={{npc=16416,name="Bronn Fitzwrench",map=1452,x=59.77,y=39.73}},rep={{21,250},{87,-500},{369,250},{470,250},{577,499}},upTo={[21]="Exalted",[369]="Exalted",[470]="Exalted",[577]="Neutral"},untilStanding={577,"Neutral"}}, -- Making Amends
    [9267] = {kind="reputation",side=0,level=60,minLevel=15,items={{2589,40},{3371,4}},zone=17,turnIn={{npc=16418,name="Mupsi Shacklefridd",map=1413,x=61.21,y=37.85}},rep={{87,-500},{470,499}},upTo={[470]="Neutral"},untilStanding={470,"Neutral"}}, -- Mending Old Wounds
    [9268] = {kind="reputation",side=0,level=60,minLevel=40,items={{4338,40},{3466,4}},zone=440,turnIn={{npc=16417,name="Rumsen Fizzlebrack",map=1446,x=50.41,y=26.25}},rep={{21,250},{87,-500},{369,499},{470,250},{577,250}},upTo={[21]="Exalted",[369]="Neutral",[470]="Exalted",[577]="Exalted"},untilStanding={369,"Neutral"}}, -- War at Sea
    [91899] = {kind="currency",side=0,level=60,minLevel=1,items={{248765,1}},turnIn={{npc=256386,name="Dokimi",map=1413,x=50.13,y=29.37},{npc=256390,name="Marcy Baker",map=1433,x=9.71,y=70.86}},currency="Merchant's Favor"}, -- A Sealed Crate
    [91900] = {kind="currency",side=0,level=60,minLevel=1,items={{248766,1}},turnIn={{npc=256386,name="Dokimi",map=1413,x=50.13,y=29.37},{npc=256390,name="Marcy Baker",map=1433,x=9.71,y=70.86}},currency="Merchant's Favor"}, -- A Sealed Crate
    [91904] = {kind="currency",side=0,level=60,minLevel=1,items={{248770,1}},turnIn={{npc=256386,name="Dokimi",map=1413,x=50.13,y=29.37},{npc=256390,name="Marcy Baker",map=1433,x=9.71,y=70.86}},currency="Merchant's Favor"}, -- A Sealed Crate
    [91905] = {kind="currency",side=0,level=60,minLevel=20,items={{248771,1}},turnIn={{npc=256386,name="Dokimi",map=1413,x=50.13,y=29.37},{npc=256390,name="Marcy Baker",map=1433,x=9.71,y=70.86}},currency="Merchant's Favor"}, -- A Sealed Crate
    [92811] = {kind="reputation",side=0,level=60,minLevel=1,items={{254432}},zone=405,turnIn={{npc=253139,name="Gorhak",map=1443,x=66.25,y=79.42}},rep={{92,-3750},{93,750}},upTo={[93]="Exalted"}}, -- Economic Warfare
    [92812] = {kind="reputation",side=2,level=60,minLevel=1,items={{254432}},zone=405,turnIn={{npc=253140,name="Molkar",map=1443,x=35.68,y=92.23}},rep={{92,750},{93,-3750}},upTo={[92]="Exalted"}}, -- Economic Warfare
    [93459] = {kind="reputation",side=0,level=13,minLevel=8,items={{258771,5}},zone=16593,turnIn={{npc=254151,name="Vayn Moongaze",map=2521,x=63.81,y=35.95}},rep={{2758,200}},upTo={[2758]="Exalted"}}, -- More Al'Aketh Ears
    [93862] = {kind="reputation",side=0,level=60,minLevel=1,items={{262917}},turnIn={{npc=256386,name="Dokimi",map=1413,x=50.13,y=29.37}},rep={{2587,50}},upTo={[2587]="Exalted"}}, -- Crate Return
    [95042] = {kind="reputation",side=2,level=25,minLevel=20,items={{6995,1}},turnIn={{npc=259649,name="Ulric Frostveil",map=1440,x=11.84,y=34.47}},classes=2,races=16,xp=2000,rep={{67,18.75},{68,75},{76,18.75},{81,18.75},{530,18.75}},upTo={[67]="Exalted",[68]="Exalted",[76]="Exalted",[81]="Exalted",[530]="Exalted"}}, -- Seeking the Kor Gem
    [97583] = {kind="experience",side=2,level=1,minLevel=1,items={{278265,1}},turnIn={{npc=269452,name="Excitable Slime",map=1458,x=57.23,y=64.81}},xp=10}, -- WRIGGLE.
  },
  goals = {
    {id="timbermaw",factions={576},standing="Neutral",side=0,when="always",quests={8466,8467,8469}},
    {id="centaur",factions={92,93},standing="Friendly",side=0,when="always",either=true,quests={92811,92812}},
    {id="booty-bay",factions={21},standing="Neutral",side=0,when="hostile",quests={5519,7725,7726,9259,9266,9268}},
    {id="ratchet",factions={470},standing="Neutral",side=0,when="hostile",quests={5519,7725,7726,9266,9267,9268}},
    {id="gadgetzan",factions={369},standing="Neutral",side=0,when="hostile",quests={1878,5519,7725,7726,9266,9268}},
    {id="everlook",factions={577},standing="Neutral",side=0,when="hostile",quests={5519,7725,7726,9266,9268}},
    {id="commerce-horde",factions={2587},standing="Honored",side=2,when="crafter",quests={93862}},
    {id="commerce-alliance",factions={2586},standing="Honored",side=1,when="crafter",quests={}},
  },
  factions = {
    [21] = "Booty Bay",
    [47] = "Ironforge",
    [54] = "Gnomeregan Exiles",
    [59] = "Thorium Brotherhood",
    [67] = "Horde",
    [68] = "Undercity",
    [69] = "Darnassus",
    [70] = "Syndicate",
    [72] = "Stormwind",
    [76] = "Orgrimmar",
    [81] = "Thunder Bluff",
    [87] = "Bloodsail Buccaneers",
    [92] = "Gelkis Clan Centaur",
    [93] = "Magram Clan Centaur",
    [169] = "Steamwheedle Cartel",
    [270] = "Zandalar Tribe",
    [349] = "Ravenholdt",
    [369] = "Gadgetzan",
    [470] = "Ratchet",
    [471] = "Wildhammer Clan",
    [530] = "Darkspear Trolls",
    [576] = "Timbermaw Hold",
    [577] = "Everlook",
    [589] = "Wintersaber Trainers",
    [809] = "Shen'dralar",
    [2586] = "Azeroth Commerce Authority",
    [2587] = "Durotar Supply and Logistics",
    [2758] = "Nightclaw Druids",
  },
}
