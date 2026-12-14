local _, ns = ...
local Progression = {}
ns.ProfessionProgression = Progression

-- Forever 1.60.1.70938 SkillLineAbility. Each row lists minimum, yellow,
-- gray, and skill points per successful craft, followed by recipe spell IDs.
-- Source CSV SHA-256: 6696abd03ef90ad250a12ac23778616c292c46f6a0082130fbe187c96ead0aa0.
local bands = {
    {1,1,5,1,1229737},
    {1,5,10,1,7421},
    {1,10,15,1,1245246,1245250,1245287,1245320,1245321},
    {1,15,55,1,2660,3115,12260},
    {1,20,20,1,1229432,1229504,1230161,1230171,1230564,1230643,1230656,1263425},
    {1,20,25,1,7418,1250793},
    {1,20,40,1,2881,3918},
    {1,20,60,1,2663},
    {1,25,30,1,1266893},
    {1,25,35,1,1266905},
    {1,25,50,1,2963},
    {1,25,70,1,2657},
    {1,30,35,1,1250788},
    {1,30,45,1,1249957,1249963,1270633},
    {1,30,60,1,2152,3919,3920},
    {1,30,65,1,3755,25124,1257013},
    {1,35,40,1,1251741},
    {1,35,60,1,2387,2393,3915},
    {1,35,75,1,1250156},
    {1,40,40,1,1252229,1252230,1252231,1255143,1255144,1255145,1255146},
    {1,40,45,1,1251729},
    {1,40,50,1,1302604},
    {1,40,55,1,2665,3116,1270635},
    {1,40,60,1,12044},
    {1,40,70,1,2149,7126,9058,9059},
    {1,45,50,1,1251735},
    {1,45,60,1,3922},
    {1,45,70,1,2385},
    {1,45,75,1,2153},
    {1,45,85,1,2538,2540,3320,7751,7752,8604,15935,21143},
    {1,50,55,1,1250779},
    {1,50,70,1,3816},
    {1,50,75,1,3304},
    {1,50,85,1,2389,2392,2394,3840,3914,7623,7624,8465,8776,12045},
    {1,50,90,1,2539,3326,6412,1249630,1249633},
    {1,55,55,1,1257368,1257369},
    {1,55,60,1,1301422,1301424,1301428,1301430,1301434,1301436,1301440,1301442,1301446,1301448,1301452,1301454,1301458,1301460},
    {1,55,60,1,1301464,1301466},
    {1,55,65,1,1266906},
    {1,55,85,1,3753,9060,9062},
    {1,55,95,1,2329,2737,4508,7183},
    {1,60,65,1,1301423,1301426,1301429,1301432,1301435,1301438,1301441,1301444,1301447,1301450,1301453,1301456,1301459,1301462},
    {1,60,65,1,1301465,1301469},
    {1,60,70,1,1302598},
    {1,60,90,1,3923,9064},
    {1,60,95,1,2397,3841,7629,7630},
    {1,60,100,1,2738,2795,3170,3319,6413},
    {1,65,70,1,1301421,1301425,1301427,1301431,1301433,1301437,1301439,1301443,1301445,1301449,1301451,1301455,1301457,1301461},
    {1,65,70,1,1301463,1301468},
    {1,65,80,1,1302161},
    {1,65,95,1,2160,5244},
    {1,65,100,1,2386,2395,2396},
    {1,65,105,1,2331,8880,9983},
    {1,65,115,1,2659},
    {1,70,75,1,1250794},
    {1,70,85,1,2964},
    {1,70,90,1,7430},
    {1,70,100,1,2159,2162,2163,3756},
    {1,70,105,1,3842,7633},
    {1,70,110,1,2661,3293,3321,7420},
    {1,75,85,1,20648},
    {1,75,95,1,19666},
    {1,75,105,1,9065},
    {1,75,110,1,3757,6686,12046,1257017},
    {1,75,115,1,3323,3324,3325,6414,14293,21144},
    {1,80,80,1,1255131,1255132,1255133,1255134,1255135,1255136,1257376,1257377,1257378,1257379,1257380,1257381},
    {1,80,85,1,7818,1250789},
    {1,80,95,1,1250157},
    {1,80,100,1,7836},
    {1,80,110,1,2161,2164,3759,3924,3925},
    {1,80,115,1,2402,3845,3847},
    {1,80,120,1,3230,7408,7428,7443,8607},
    {1,85,85,1,1252237,1252238,1252239,1252240,1252241},
    {1,85,90,1,1251742},
    {1,85,95,1,3929,3930},
    {1,85,115,1,3763},
    {1,85,120,1,2399,3843,1257370,1257371,1257372,1257373,1257374,1257375},
    {1,85,125,1,3294,1244645,1252262,1252263,1252264,1252265,1252266},
    {1,90,95,1,1251730,1317958},
    {1,90,105,1,2165,3817,3931},
    {1,90,110,1,2406,426607},
    {1,90,115,1,2664},
    {1,90,120,1,3761,3977,8322,1255137,1255138,1255139,1255140,1255141,1255142},
    {1,90,130,1,2541,2542,6415,6416,6499,6617,7426,7753,7754,7827},
    {1,95,95,1,1283400},
    {1,95,100,1,1251736},
    {1,95,110,1,1255123,1255124},
    {1,95,125,1,2158,3926,6702,7953},
    {1,95,130,1,2401,6521,12047},
    {1,95,135,1,7454},
    {1,100,100,1,1252242,1252243,1252244,1252245,1252246},
    {1,100,105,1,1250780,1250801,1266907},
    {1,100,115,1,2674,3117},
    {1,100,125,1,2167,2169,2658,3337,3762,9070,24940,1255125,1255126,1255127,1255128,1255129,1255130},
    {1,100,130,1,6703,7817,9068},
    {1,100,135,1,3758,7639,1257382,1257383,1257384,1257385,1257386,1257387},
    {1,100,140,1,3371,7457,9513},
    {1,105,105,1,1255110,1255111,1255112,1255113,1255114,1255115,1257394,1257395,1257396,1257397,1257398,1257399},
    {1,105,120,1,1249964},
    {1,105,125,1,1249958},
    {1,105,130,1,7133,7954},
    {1,105,135,1,3928},
    {1,105,140,1,2403,3844},
    {1,105,145,1,7748,7766},
    {1,105,155,1,3937,3938},
    {1,110,120,1,3839},
    {1,110,135,1,2168,1255116,1255117,1255118,1255119,1255120,1255121},
    {1,110,140,1,3491,3973,1252257,1252258,1252259,1252260,1252261,1252351},
    {1,110,145,1,3848,3850,3866,8467,1257388,1257389,1257390,1257391,1257392,1257393},
    {1,110,150,1,3292,7771,14807,1248458},
    {1,115,120,1,1317962},
    {1,115,130,1,8334,8339},
    {1,115,140,1,7135,7955},
    {1,115,145,1,3328,3932,6517,1252252,1252253,1252254,1252255,1252256},
    {1,115,150,1,6688,7643,1250154},
    {1,115,155,1,2543,2544,7776,7779,7782,8367},
    {1,120,125,1,1250795},
    {1,120,130,1,3869},
    {1,120,145,1,2166,9072,9074},
    {1,120,155,1,3849,7892,7893},
    {1,120,160,1,2546,3171,3370,7179,7786,7788,8240,25704,448624,1248459},
    {1,120,170,1,3941},
    {1,125,125,1,1263031},
    {1,125,130,1,8768,1250791},
    {1,125,135,1,20649,23190},
    {1,125,145,1,3945,3946,3947,19667,1293088},
    {1,125,150,1,3766,3767,9145,26416,26417,26418,428424,1255104,1255105,1255106,1255107,1255108,1255109},
    {1,125,155,1,3852,1252277,1252278,1252279,1252280,1252281,1252352},
    {1,125,160,1,3851,3855,3868,1257400,1257401,1257402,1257403,1257404,1257405},
    {1,125,165,1,2545,8238,1252566},
    {1,125,175,1,3942,3944},
    {1,130,130,1,1255088,1255089,1255090,1255092,1255093,1257413,1257414,1257415,1257416,1257417,1257418},
    {1,130,135,1,14379},
    {1,130,140,1,3307,3870,8760},
    {1,130,155,1,3768,3936,1249631,1249634},
    {1,130,160,1,3295,3330,3933,3934,6690,1252232,1257406,1257407,1257408,1257409,1257410,1257411},
    {1,130,170,1,2548,3372,6417,6501,7255,7745,7793,7795,7841,13378},
    {1,130,180,1,1266908},
    {1,135,140,1,1251743,1257412},
    {1,135,145,1,3818,8483,8762,424641,1249965},
    {1,135,160,1,3770,3856,3978,9146,9147,1255097,1255098,1255099,1255100,1255101,1255102,1255103},
    {1,135,165,1,2673,3296,3331,8758,9986,1252233,1252234},
    {1,135,175,1,2547,3172,13380,13419,1244646},
    {1,140,140,1,1262996,1263032,1263034,1263041,1263056},
    {1,140,145,1,1250802,1251731},
    {1,140,165,1,3765,3769,9148},
    {1,140,170,1,3333,3854,8780,9987,1252235,1252267,1252268,1252269,1252270,1252271},
    {1,140,180,1,2549,6418,7755,13421,13464,1248703,1248739,1248745,1248748,1248752,1248754,1248755,1248757,1248760},
    {1,140,180,1,1248805},
    {1,140,190,1,3950},
    {1,145,145,1,1257426,1257427,1257428,1257429,1257430,1257431,1262978},
    {1,145,150,1,3865,1251737,1266909},
    {1,145,155,1,3871,12091},
    {1,145,165,1,3760,3780,9193,9194},
    {1,145,170,1,3764,3939,3940,9149},
    {1,145,175,1,3813,3859,6518,6692,8782,1257419,1257420,1257421,1257422,1257423,1257424},
    {1,145,185,1,3173,3174,7857,7859},
    {1,145,195,1,3953,1266910},
    {1,150,155,1,1250781},
    {1,150,160,1,8489,1286796},
    {1,150,170,1,3771,3772,7837,9271,1255082,1255083,1255084,1255085,1255086,1255087},
    {1,150,175,1,9269,23066,23067,23068},
    {1,150,180,1,3297,3334,3857,8784},
    {1,150,190,1,3176,3377,3397,6419,7861,7863,7867,12584},
    {1,155,155,1,1252305,1252306,1252307,1252308,1252309,1255075,1255076,1255077,1255078,1255079,1255080,1255081},
    {1,155,175,1,3774,7147,23399,1255095,1255096},
    {1,155,180,1,3494,3506,3949,12259,1252353},
    {1,155,185,1,3336,3858,7221,8764,9985,12093,1249959,1252236,1252272,1252273,1252274,1252275,1252276},
    {1,155,195,1,3177,13485,13501},
    {1,160,170,1,3872},
    {1,160,180,1,3958,4096,4097,9195,25125},
    {1,160,185,1,3492,3504,6458,9811,9813},
    {1,160,190,1,3860,6693,8766,8772,8786},
    {1,160,200,1,3373,7256,9273,13522,24418},
    {1,165,165,1,3569},
    {1,165,175,1,21945},
    {1,165,185,1,3775,6704,7149},
    {1,165,190,1,3501,3952,7222},
    {1,165,195,1,3863,8774,8789},
    {1,165,205,1,2333,6500,7845,13503,13536,13538,15853,1248460},
    {1,170,175,1,1250796,1317959},
    {1,170,185,1,3308},
    {1,170,190,1,3773,7151,8791,9196,9197},
    {1,170,195,1,3495,3502,3507,3954,1252282},
    {1,170,200,1,3861,6695,435841,435848},
    {1,170,210,1,3376,3961,13529,13607,13612,13617,13620},
    {1,175,175,1,10097,10482},
    {1,175,180,1,20650,1266912},
    {1,175,185,1,3873,9918,9920,9921},
    {1,175,195,1,3776,3957,9198,12585,12586,19668},
    {1,175,200,1,3493,3505,3955,3956,9814,26420,26421,26422,1252283},
    {1,175,205,1,8770,8793,8795},
    {1,175,215,1,3188,3398,3962,3963,6624,12590,13622,13626,13628,13631,13635,14809,1244647},
    {1,180,185,1,14380,1250790,1308178,1308179,1308180},
    {1,180,200,1,3778,3959,7153,8799,9201},
    {1,180,205,1,3496,3508,9818,15972},
    {1,180,210,1,8797},
    {1,180,220,1,3452,13637,13640},
    {1,185,190,1,1301526,1301527,1301528,1301529,1301530,1301531,1301532,1301533,1301534,1301535,1301536,1301537,1301538,1301539},
    {1,185,190,1,1301540,1301541},
    {1,185,195,1,12059,12061,1249966},
    {1,185,205,1,3960,6661,6705,7156,9202,21943,22711},
    {1,185,210,1,3498,3513,7223,9820,1252354},
    {1,185,215,1,3862,3864,8802,12048,12049,1257435,1257437,1257438,1257439,1257440,1257441,1257442},
    {1,185,225,1,3448,3965,8243,13642},
    {1,190,195,1,1251732,1266914},
    {1,190,200,1,12064},
    {1,190,205,1,1286792},
    {1,190,210,1,3777,9206},
    {1,190,215,1,3503,7224,15973,21913,1252355},
    {1,190,220,1,8804,12050,12052},
    {1,190,230,1,3399,3449,3967,7828,13644,13646,13648},
    {1,195,200,1,1251738},
    {1,195,205,1,12075},
    {1,195,215,1,3779,9207,9208,10487,10490,12587,1255065,1255066,1255067,1255068,1255069,1255070,1255071},
    {1,195,220,1,3511,1252286},
    {1,195,225,1,12053,12055,12056,12060},
    {1,195,235,1,3450,6618,12589,13653,13655,13657,14810,439134},
    {1,200,205,1,1250776,1250782,1317963},
    {1,200,210,1,12077,12080},
    {1,200,220,1,3979,9926,9928,10499,10507,10509,11643,23069,435819,435827,435910,435956,1250151,1252356},
    {1,200,225,1,3497,3500,3515,9916,11454,1252287,1252288,1252315,1252316,1252317,1252318,1252319},
    {1,200,230,1,12063,1295834},
    {1,200,240,1,3451,3972,12591,13659,13661,15255},
    {1,205,205,1,12715,12895,15633,1255008,1255060,1255061,1255062},
    {1,205,210,1,15628,1250784,1308183,1308184,1308185,1308186},
    {1,205,215,1,12085,12089,431362,1257443},
    {1,205,225,1,3966,9931,9933,10511,10516,10518,1255073,1255074},
    {1,205,235,1,12065,12066,12067,12069,12070,12071,12072,12073,12074,27658},
    {1,205,245,1,7258,11449,12760,13663},
    {1,210,215,1,18401},
    {1,210,230,1,9935,9937,9939,10520,25126,1252357},
    {1,210,235,1,9993},
    {1,210,240,1,12076,12078,12079,1257450,1257451,1257452,1257453,1257454,1257455},
    {1,210,250,1,7257,7259,12596,13687,21923,21931},
    {1,215,225,1,1249967},
    {1,215,235,1,3968,9945,9950,10525,10529,10531,10533,1252358},
    {1,215,245,1,12081,12082,12084,12086,12088},
    {1,215,255,1,3400,3453,4094,7213,11450,12599,12603,13028,13689,13693,15855,15856,15861,15863},
    {1,215,255,1,15865,20916,25954},
    {1,220,240,1,3969,3971,9952,9954,10542,10544,10546,10619,10621,14930,14932,1252291,1255000,1255001},
    {1,220,240,1,1255002,1255003,1255004,1255005,1255006,1255007},
    {1,220,245,1,9995},
    {1,220,250,1,12092,26403,26407,1257456,1257457,1257458,1257459,1257460,1257461},
    {1,220,260,1,3454,11448,11451,12609,13695,13698,13700,13702},
    {1,225,225,1,22331},
    {1,225,230,1,439156},
    {1,225,235,1,19047,435964,435966},
    {1,225,245,1,9957,9959,9961,10548,10552,10630,12594,12595,12716,12717,12718,12899,19058,439118},
    {1,225,250,1,9997,11458,26423,26424,26425},
    {1,225,255,1,18402,18403,18404},
    {1,225,265,1,11452,11453,11456,13746,13794,1248498,1248974,1249006,1249015,1249019,1249057,1249058,1249059,1249060},
    {1,225,265,1,1249061,1249064,1249069,1249070,1249071},
    {1,230,230,1,10098,14891},
    {1,230,235,1,16639,16640,16641,1266920},
    {1,230,250,1,9964,9966,9968,9970,10554,10556,10558,10560,12597,12897,12902,1252325,1252326,1252327},
    {1,230,250,1,1252328,1252329,1252360,1255055,1255056,1255057,1255058,1255059},
    {1,230,255,1,10001},
    {1,230,260,1,18405,18406,18407,18408,18411,26085,1257465,1257466,1257467,1257468,1257469,1257470,1257471},
    {1,230,270,1,4942,12755,13815,13817,13822,22808,1244648,1249632},
    {1,235,240,1,1317960},
    {1,235,255,1,9972,10562,10564,12903,1254965,1254966},
    {1,235,260,1,10003},
    {1,235,265,1,18410},
    {1,235,275,1,12619,12754,13836,13841},
    {1,240,260,1,9974,9979,9980,10566,10568,12607,12614},
    {1,240,265,1,10005},
    {1,240,270,1,18409,18412,18413,18414,18415,18416},
    {1,240,280,1,11459,11479,11480,13846,13858,15906,15910,21175},
    {1,245,265,1,8895,10570,10572,10574,10632,10647,12615,12616,12905,16642,16643,26442,1255050,1255051},
    {1,245,265,1,1255052,1255053,1255054,1266919},
    {1,245,270,1,10007,10009},
    {1,245,275,1,18417,18418,18419,18420,18421,27659,27724},
    {1,245,285,1,11460,12621,13868,13882,13887,13890,15833},
    {1,250,250,1,16153},
    {1,250,255,1,1251751,1266924},
    {1,250,260,1,17180,17181,17551,19669,19788,20201},
    {1,250,270,1,10650,12617,12618,12906,16644,19048,23070,23507},
    {1,250,275,1,10011,1252330,1252331,1252332,1252333,1252334},
    {1,250,280,1,18422,18423,18424,18434,1257479,1257480,1257481,1257482,1257483,1257484},
    {1,250,290,1,11461,11464,11465,13905,13915,13917},
    {1,255,260,1,1250778},
    {1,255,270,1,1249968},
    {1,255,275,1,12907,16645,19049,19050,1254994,1254995,1254996,1254997,1255043,1255044,1255045,1255046,1255047},
    {1,255,280,1,10013},
    {1,255,285,1,18437,18438},
    {1,255,295,1,11466,11467,11468,13931,13933,13935},
    {1,260,270,1,23129},
    {1,260,280,1,12620,12759,12908,15292,16646,16647,19051,19052,19053,25127,1252310,1252311,1252312,1252313},
    {1,260,280,1,1252314},
    {1,260,285,1,10015},
    {1,260,290,1,18436,18439,18441,18442,26086},
    {1,260,300,1,11472,11473,13937,13939},
    {1,265,285,1,12622,12758,15293,16648,16649,16650,19055,19059,19060,19061,19062},
    {1,265,295,1,18444,1257487},
    {1,265,305,1,11476,11477,11478,13941,13943,13945,15915,15933,18238,18239,18241,20626,22480,26277},
    {1,270,275,1,1251749},
    {1,270,280,1,23071},
    {1,270,290,1,12624,15294,16651,19063,19064,19065,19066,19067,19068,19567,1252320,1252321,1252322,1252323},
    {1,270,290,1,1252324,1252362,1252363,1254982,1254983,1254984,1254985,1255031,1255032,1255033,1255034,1255035,1266923},
    {1,270,300,1,18440,18445,18446,18560,23662,23664,27660,27725,1257492},
    {1,270,310,1,13947,13948,17552},
    {1,275,275,1,1249637},
    {1,275,280,1,1266925,1317964},
    {1,275,285,1,23096,26426,26427,26428},
    {1,275,290,1,17187,17559,17560,17561,17562,17563,17564,17565,17566},
    {1,275,295,1,15295,16652,16653,19070,19071,19072,19073,22757,23080,24655,1255030},
    {1,275,300,1,16969,16970},
    {1,275,305,1,18449,18450,18451},
    {1,275,315,1,3175,17553,20008},
    {1,280,285,1,1250777,1250787,1250797,1250799,1251748},
    {1,280,300,1,15296,16654,16667,19074,19075,19076,19077,19078,19079,19080,19790,19791,19792,23077},
    {1,280,300,1,1328948},
    {1,280,305,1,16971,16973,16978},
    {1,280,310,1,18453,1250144,1250147},
    {1,280,320,1,17554,18240,18242,20020},
    {1,285,290,1,1250786,1251747,1251752},
    {1,285,295,1,22813,22815,23079},
    {1,285,305,1,16655,16656,16660,19081,19082,19083,19084,19085,19086,19793,23078,23486,23489,23628},
    {1,285,305,1,23632,23703,23705,25128,463869},
    {1,285,310,1,16983},
    {1,285,315,1,18447,19435},
    {1,285,325,1,13898,15596,17555,20014,20017},
    {1,290,295,1,1250785,1250792,1251734,1297120,1297123,1297138,1297141,1317961},
    {1,290,310,1,16657,16658,16659,16661,16728,19087,19088,19089,19090,19794,20872,20874,1254974},
    {1,290,315,1,16984,16985},
    {1,290,320,1,18448,22902},
    {1,290,330,1,17557,18243,18244,20009,20012,24365,24366,1231583},
    {1,295,300,1,1251740,1297121,1297122,1297124,1297125,1297139,1297140,1297142,1297143},
    {1,295,310,1,16746},
    {1,295,315,1,16662,16663,16664,16665,16991,19091,19092,19795,19796,19814,23650,23652,23653,26443},
    {1,295,315,1,28327},
    {1,295,325,1,18452,22867,22868,22869,22870},
    {1,295,335,1,17570,17571,20024,20026},
    {1,300,315,1,1306126},
    {1,300,320,1,16725,16726,16730,19098,19100,19101,23629},
    {1,300,330,1,24901,24902,24903},
    {1,300,340,1,17572,17573,20016,24367},
    {1,301,310,1,25146},
    {1,305,310,1,1250800},
    {1,305,320,1,463866},
    {1,305,325,1,16731,16732,19102,19103,19799,19800,19815,24847},
    {1,305,334,1,23663},
    {1,305,335,1,23665},
    {1,305,345,1,17574,17575,17576,17577,17578,20015,20029,24368},
    {1,310,320,1,22967},
    {1,310,330,1,16724,19054,19094,19095,19097,19104,19107,19819,19825,22732,22921,22922,22923,23081},
    {1,310,330,1,24654,24846,24848,24849,24850,24851,25129,25130,26279,471400},
    {1,310,340,1,18454,18456,18457,18458,22866},
    {1,310,350,1,17580,20028,20051,23799,23800,23801,27837},
    {1,315,330,1,17634,17635,17636,17637,17638,24266},
    {1,315,335,1,20853,23704,23706},
    {1,315,345,1,18455,20848,20849,23666,23667,24091,24092,24093,26087,28205,28207,28208,28209,28210},
    {1,315,345,1,28480,28481,28482,461727},
    {1,315,355,1,18245,18246,18247,20010,20013,20023,20030,20033,22761},
    {1,320,330,1,1292920,1292921,1292923,1292924,1292925,1292926,1292927,1292928,1292929,1292930,1292931,1292932,1292933,1292934},
    {1,320,330,1,1292935,1292936,1292937,1292938,1292939,1292940,1292941,1292942,1292943,1292944,1292945,1292946,1292947,1292948},
    {1,320,330,1,1292949,1292950,1292951,1292952,1292953,1292954,1292955,1292956,1292957,1292958,1292959,1292960,1292961,1292962},
    {1,320,330,1,1292963,1292964,1292965,1292966,1292967,1292968,1292969,1292970,1292971,1292972,1292973,1292974,1292975,1292976},
    {1,320,330,1,1292977,1292978,1292979,1292980,1292981,1292982,1292983,1292984,1292985,1292986,1292987,1292988,1299914,1299915},
    {1,320,330,1,1299916,1299917},
    {1,320,340,1,16729,16741,16742,16744,16745,16988,16990,16992,16993,16994,16995,19093,19830,19831},
    {1,320,340,1,19833,20854,20855,20873,20876,20890,20897,22704,22727,22793,22795,22797,22926,22927},
    {1,320,340,1,22928,23082,23633,23636,23637,23638,23639,23707,23708,23709,23710,24121,24122,24123},
    {1,320,340,1,24124,24125,24136,24137,24138,24139,24140,24141,24356,24357,24399,24703,24912,24913},
    {1,320,340,1,24914,26011,27585,27586,27587,27588,27589,27590,27829,27830,27832,28219,28220,28221},
    {1,320,340,1,28222,28223,28224,28242,28243,28244,28461,28462,28463,28472,28473,28474,1252344,1252345},
    {1,320,340,1,1252346,1252368,1266935,1266937,1266938,1266940},
    {1,320,350,1,22759},
    {1,320,360,1,20011,20025,20031,20032,20034,20035,20036,22749,22750,23802,23803,23804,25072,25073},
    {1,320,360,1,25074,25078,25079,25080,25081,25082,25083,25084,25086,463871,1213610,1213622,1213626,1219579},
    {1,320,360,1,1219580,1219587,1220624,1248607,1248636,1248640,1248645,1248650,1248661,1248665,1249128,1249152,1249154},
    {1,325,350,1,21161},
    {1,325,365,1,24801,25659,470359,470370},
    {40,50,90,1,2662},
    {40,65,105,1,2739},
    {40,70,110,1,2332},
    {50,80,120,1,2334},
    {60,90,130,1,2335},
    {75,115,145,1,2740},
    {80,85,125,1,2666},
    {85,120,150,1,2741},
    {90,95,135,1,2667},
    {95,120,150,1,2668},
    {95,125,155,1,2742},
    {105,120,150,1,2670},
    {120,125,155,1,2672},
    {135,150,180,1,2675},
}
local bundled = {}
for _, group in ipairs(bands) do
    local orange, yellow, gray = group[1], group[2], group[3]
    local threshold = {orange=orange, yellow=yellow, green=math.floor((yellow+gray)/2), gray=gray, skillUps=group[4]}
    for i=5,#group do bundled[group[i]]=threshold end
end

local function number(value, minimum)
    local E=ns.Forever
    if E and E.Public and not E.Public(value) then return end
    if type(value)=='number' and value>=minimum and value<math.huge then return value end
end

local function read(fn, ...)
    if type(fn)~='function' then return end
    local E=ns.Forever
    if E and E.Call then return E.Call(fn, ...) end
    local ok, a, b, c, d, e, f, g, h=pcall(fn, ...)
    if ok then return a, b, c, d, e, f, g, h end
end

local function recipeID(recipe)
    if type(recipe)=='table' then recipe=recipe.spellID or recipe.recipeID or recipe.id end
    return number(recipe,1)
end

local function skillUpAPI()
    local addon=_G.SkillUpForever
    local api=type(addon)=='table' and addon.API
    if type(api)=='table' and api.version==1 then return api end
end

function Progression.Thresholds(recipe)
    local id=recipeID(recipe)
    if not id then return end
    local api=skillUpAPI()
    local live=api and read(api.RecipeSkill,id)
    local fallback=bundled[id]
    if type(live)=='table' then
        local orange,yellow,green,gray=number(live.orange,0),number(live.yellow,0),number(live.green,0),number(live.grey,0)
        if orange and yellow and green and gray and orange<=yellow and yellow<=green and green<=gray then
            return {orange=orange,yellow=yellow,green=green,gray=gray,
                bonus=number(live.chanceBonus,0),skillUps=fallback and fallback.skillUps}, 'SkillUp Forever'
        end
    end
    if fallback then return fallback, 'Forever client data (base chance)' end
end

-- The unmodified chance is certain through orange, then falls linearly to gray.
-- Working Overtime is an additive percentage-point bonus and cannot revive gray recipes.
function Progression.SkillChance(threshold, skill)
    skill=number(skill,0)
    if type(threshold)~='table' or not skill then return end
    local orange,yellow,gray=number(threshold.orange,0),number(threshold.yellow,0),number(threshold.gray,0)
    if not (orange and yellow and gray and orange<=yellow and yellow<=gray) then return end
    if skill<orange then return end
    if skill<yellow then return 1 end
    if skill>=gray then return 0 end
    local remaining=(gray-skill)/(gray-yellow)
    return math.min(1,remaining+(number(threshold.bonus,0) or 0)/100)
end

local function professionRank(state, profession)
    if not state or not profession then return end
    local professions=ns.ForeverFacts and ns.ForeverFacts.professionIDs or {}
    local skillLine=professions[profession]
    local known=state.skills and state.skills[profession]
    local base=skillLine and state.professionRanks and number(state.professionRanks[skillLine],0)
    base=base or known and number(known.rank,0)
    if not base then return end
    local trades=C_TradeSkillUI
    local book=trades and read(trades.GetBaseProfessionInfo)
    if type(book)=='table' and (skillLine and book.professionID==skillLine or book.displayName==profession) then
        local cap=number(book.maxSkillLevel,1) or known and number(known.cap,1)
        return base,math.max(0,base+(number(book.skillModifier,-1000) or 0)),cap
    end
    if skillLine then
        local slots={read(GetProfessions)}
        for slot=1,6 do
            local index=number(slots[slot],1)
            if index then
                local _,_,_,maximum,_,_,id,bonus=read(GetProfessionInfo,index)
                if id==skillLine then
                    local cap=number(maximum,1) or known and number(known.cap,1)
                    return base,math.max(0,base+(number(bonus,-1000) or 0)),cap
                end
            end
        end
    end
    return base,base,known and number(known.cap,1)
end

-- Where a recipe stands for this character right now, or nil for a profession the character
-- does not know or a recipe without skill bands. kind: 'red' (needs more skill), 'capped'
-- (rank cap reached, next rank untrained), 'orange', 'yellow', 'green' or 'gray'.
Progression.DifficultyColors={orange='ff8040',yellow='ffff00',green='40bf40',gray='808080',capped='808080',red='ff2020'}
function Progression.Standing(recipe, state)
    if type(recipe)~='table' or type(recipe.profession)~='string' then return end
    if not state then state=ns.Forever and ns.Forever.state end
    local base,rank,cap=professionRank(state,recipe.profession)
    if not base or base<1 or not rank then return end
    local required=number(recipe.requiredSkill,1) or number(recipe.skill,1)
    if required and rank<required then return {kind='red',required=required,rank=rank} end
    if cap and base>=cap then return {kind='capped',chance=0,required=required,rank=rank} end
    local threshold=Progression.Thresholds(recipe)
    if not threshold then return end
    local chance=Progression.SkillChance(threshold,math.max(rank,threshold.orange))
    if not chance then return end
    local kind=chance<=0 and 'gray' or rank<threshold.yellow and 'orange'
        or rank<(number(threshold.green,0) or threshold.gray) and 'yellow' or 'green'
    return {kind=kind,chance=chance,required=required,rank=rank}
end

-- The standing as short text ("73% skill-up"), colored in the game's difficulty color.
function Progression.StandingText(standing)
    if type(standing)~='table' then return end
    local text
    if standing.kind=='red' then text='Learn at '..standing.required..' (you: '..standing.rank..')'
    elseif standing.kind=='capped' then text='No skill-up until you train the next rank'
    elseif standing.kind=='gray' then text='No skill-up (gray)'
    else text=math.floor(standing.chance*100+.5)..'% skill-up' end
    return text,Progression.DifficultyColors[standing.kind]
end

function Progression.IsRankUnlock(recipe, itemID)
    local data=ns.ProfessionLevelingData
    local training=data and data.Training and data.Training[recipe.profession]
    for _,unlock in pairs(training or {}) do
        if itemID and unlock.itemID==itemID then return true end
    end
    return false
end

function Progression.CanBenefitFromPurchase(recipe, state, itemID)
    if Progression.IsRankUnlock(recipe,itemID) then return true end
    local _,rank=professionRank(state,recipe.profession)
    local required=number(recipe.requiredSkill,0)
    if not rank or not required then return false end
    local firstCraftRank=math.max(rank,required)
    local threshold=Progression.Thresholds(recipe)
    if threshold then
        local chance=Progression.SkillChance(threshold,math.max(firstCraftRank,threshold.orange))
        return chance~=nil and chance>0
    end

    -- The client can supply a gray cutoff for a recipe absent from the bundled bands.
    local id=recipeID(recipe)
    local info=id and C_TradeSkillUI and read(C_TradeSkillUI.GetRecipeInfo,id)
    if type(info)~='table' or not ns.Forever.Public(info) or number(info.recipeID,1)~=id then return false end
    local gray=number(info.maxTrivialLevel,1)
    return gray~=nil and firstCraftRank<gray
end

function Progression.CanReachMilestone(recipe, state, milestone, context)
    if not state or not recipe or recipe.known~=true or type(recipe.reagents)~='table' or not next(recipe.reagents) then return false end
    local id=recipeID(recipe)
    local threshold=Progression.Thresholds(id)
    if not threshold then return false end

    local base,rank,cap
    if context and context.state==state and context.profession==recipe.profession then
        base,rank,cap=context.base,context.rank,context.cap
    else
        base,rank,cap=professionRank(state,recipe.profession)
        if context then
            context.state,context.profession=state,recipe.profession
            context.base,context.rank,context.cap=base,rank,cap
            context.bagCounts={}
        end
    end
    local goal=number(milestone,1)
    if not base or base<1 or not rank or not cap or not goal then return false end
    goal=math.min(goal,cap)
    if goal<=base then return false end

    local required=number(recipe.requiredSkill,0)
    if required and rank<required then return false end
    -- Check both ends of the guaranteed range without relying on a chance buff.
    local band=threshold.bonus and {orange=threshold.orange,yellow=threshold.yellow,gray=threshold.gray} or threshold
    if Progression.SkillChance(band,rank)~=1 then return false end

    local possible=math.huge
    local itemCount=C_Item and C_Item.GetItemCount or GetItemCount
    local bagCounts=context and context.bagCounts
    for itemID,quantity in pairs(recipe.reagents) do
        if not number(itemID,1) or not number(quantity,1) or quantity%1~=0 then return false end
        local have=state.inventory and state.inventory[itemID]
        if have==nil then
            have=bagCounts and bagCounts[itemID]
            if have==nil then
                have=number(read(itemCount,itemID,false),0) or false
                if bagCounts then bagCounts[itemID]=have end
            end
        end
        if not number(have,0) or have<quantity then return false end
        possible=math.min(possible,math.floor(have/quantity))
    end

    local gains=number(threshold.skillUps,1) or 1
    local trade=C_TradeSkillUI
    local info=trade and not read(trade.IsTradeSkillLinked) and not read(trade.IsTradeSkillGuild) and read(trade.GetRecipeInfo,id)
    if type(info)=='table' and ns.Forever.Public(info) and number(info.recipeID,1)==id then
        if ns.Forever.Public(info.learned) and info.learned==false then return false end
        gains=number(info.numSkillUps,1) or gains
    end
    if gains%1~=0 then return false end
    local crafts=math.ceil((goal-base)/gains)
    if possible<crafts then return false end
    local lastRank=math.max(base,rank)+(crafts-1)*gains
    if Progression.SkillChance(band,lastRank)~=1 then return false end
    return true,crafts
end

-- ItemSparse BuyPrice and VendorStackCount from Forever 1.60.1.70938,
-- restricted to basic supplies corroborated by local Forever merchant observations.
local vendorListPrices={
    [2320]={10,1}, [2321]={100,1}, [2324]={25,1}, [2605]={100,1},
    [2880]={100,1}, [3371]={20,5}, [3372]={200,5}, [3466]={2000,1},
    [3857]={500,1}, [4289]={50,1}, [4470]={38,1}, [6260]={50,1}, [6261]={1000,1},
}

local function reagentPrice(itemID, state)
    local E=ns.Forever
    local merchant=E and E.activeRecipeMerchant
    local current=merchant and merchant.items and merchant.items[itemID]
    local cheapest, source, ageDays
    local function vendor(offer, label)
        local price=offer and offer.verifiedCoinCost and number(offer.price,0)
        local pack=offer and number(offer.quantity,1)
        if not price or not pack then return end
        local unit=price/pack
        if not cheapest or unit<cheapest then cheapest,source=unit,label end
    end
    if current and current.stock~=0 then vendor(current,'open vendor') end
    for id,contact in pairs(E and E.vendors or {}) do
        if (not merchant or id~=merchant.npcID) and (not state or not state.faction or not contact.faction
            or contact.faction==state.faction or contact.faction=='Neutral') then
            vendor(contact.offers and contact.offers[itemID],'observed vendor')
        end
    end
    local list=vendorListPrices[itemID]
    if not cheapest and list then cheapest,source=list[1]/list[2],'vendor list price' end
    local market,marketSource,marketAge
    local api=Auctionator and Auctionator.API and Auctionator.API.v1
    if api then
        market=number(read(api.GetAuctionPriceByItemID,'GrindingForever',itemID),1)
        if market then
            marketSource='Auctionator cache'
            marketAge=number(read(api.GetAuctionAgeByItemID,'GrindingForever',itemID),0)
        end
    end
    if not market and TSM_API then
        market=number(read(TSM_API.GetCustomPriceValue,'first(DBRecent, DBMinBuyout, DBMarket)','i:'..itemID),1)
        if market then marketSource='TradeSkillMaster cache' end
    end
    if not api and not TSM_API then market,marketSource,marketAge=Progression.SavedAuctionPrice(itemID) end
    if market and (not cheapest or market<cheapest) then cheapest,source,ageDays=market,marketSource,marketAge end
    return cheapest,source,ageDays
end

-- The lowest buyout GF saw for an item at the auction house in the last two weeks (QuestPlan saves
-- these while the player browses). Used only when no auction addon supplies prices.
local AUCTION_DAYS=14
function Progression.SavedAuctionPrice(itemID)
    local E=ns.Forever
    local prices=E and type(E.db)=='table' and type(E.db.auctionPrices)=='table' and E.db.auctionPrices
    local seen=prices and prices[itemID]
    local price=type(seen)=='table' and number(seen.p,1)
    if not price then return end
    local now=number(read(time),0)
    local age=now and number(seen.t,0) and (now-seen.t)/86400
    if age and age>AUCTION_DAYS then return end
    return price,'GF auction prices',age
end

-- What a crafted item fetches: the auction price less the 5% cut when one is known, else its vendor sell price.
function Progression.ItemValue(itemID)
    if not number(itemID,1) then return end
    local market
    local api=Auctionator and Auctionator.API and Auctionator.API.v1
    if api then market=number(read(api.GetAuctionPriceByItemID,'GrindingForever',itemID),1)
    elseif TSM_API then market=number(read(TSM_API.GetCustomPriceValue,'first(DBRecent, DBMinBuyout, DBMarket)','i:'..itemID),1)
    else market=Progression.SavedAuctionPrice(itemID) end
    if market then return market*0.95,'auction' end
    local getInfo=C_Item and C_Item.GetItemInfo or GetItemInfo
    local info=type(getInfo)=='function' and {pcall(getInfo,itemID)} or {}
    local sell=info[1] and number(info[12],1)
    if sell then return sell,'vendor' end
end

function Progression.UnitPrice(itemID, state)
    if not number(itemID,1) then return end
    return reagentPrice(itemID,state)
end

local function reagentAmounts(recipe, id)
    local amounts=recipe.fulfillment and recipe.fulfillment.reagents or recipe.reagents
    if amounts and next(amounts) then return amounts end
    local data=ns.RecipeSourceFacts
    local facts=data and data.ingredients and data.ingredients[id]
    if facts and next(facts) then
        amounts={}
        for _,entry in ipairs(facts) do amounts[entry[1]]=entry[2] end
        return amounts
    end
    local api=skillUpAPI()
    local result=api and read(api.Recipe,id)
    if type(result)=='table' and type(result.reagents)=='table' then
        amounts={}
        for _,entry in ipairs(result.reagents) do
            if number(entry.itemID,1) and number(entry.quantity,1) then amounts[entry.itemID]=entry.quantity end
        end
        return amounts
    end
    -- The client's own schematic, for a recipe GF has no reagent facts for (basic reagents only).
    local schematic=C_TradeSkillUI and read(C_TradeSkillUI.GetRecipeSchematic,id,false)
    if type(schematic)=='table' and type(schematic.reagentSlotSchematics)=='table' then
        amounts={}
        for _,slot in ipairs(schematic.reagentSlotSchematics) do
            local reagent=type(slot)=='table' and type(slot.reagents)=='table' and slot.reagents[1]
            local quantity=type(slot)=='table' and number(slot.quantityRequired,1)
            if reagent and number(reagent.itemID,1) and quantity and (slot.required~=false) then
                amounts[reagent.itemID]=(amounts[reagent.itemID] or 0)+quantity
            end
        end
        if next(amounts) then return amounts end
    end
end

-- The item a recipe makes: the client's schematic, else GF's recipe facts.
function Progression.ProductID(recipe)
    local id=recipeID(recipe)
    if not id then return end
    if type(recipe)=='table' and number(recipe.productID,1) then return recipe.productID end
    local E=ns.Forever
    local record=E and E.recipes and E.recipes[id]
    if record and number(record.productID,1) then return record.productID end
    local schematic=C_TradeSkillUI and read(C_TradeSkillUI.GetRecipeSchematic,id,false)
    if type(schematic)=='table' and number(schematic.outputItemID,1) then return schematic.outputItemID end
end

-- Sort values for the game's profession window. Each is nil when it cannot be worked out.
-- chance: 0..1 now. costPerPoint: copper per expected skill point. profit: copper per craft.
function Progression.SortValues(recipe, state)
    local id=recipeID(recipe)
    if not id then return {} end
    local standing=Progression.Standing(recipe,state)
    local chance=standing and standing.chance
    if standing and standing.kind=='red' then chance=nil end
    local described=Progression.Describe(recipe,state,nil,1) or {}
    local values={chance=chance,kind=chance and standing.kind,costPerPoint=chance and chance>0 and described.costPerSkillCopper or nil}
    local value=Progression.ItemValue(Progression.ProductID(recipe))
    if value and described.costCopper then values.profit=value-described.costCopper end
    return values
end

-- Orders recipes for a sort mode: 'chance' (best first), 'cost' (cheapest skill point first) or
-- 'profit' (most first). For chance: colours orange, yellow, green, gray (and capped), then unknown chances; within
-- a colour the percent as the row shows it, rounded; among the same shown percent, recipes the player can craft now
-- (entry.craftable) first (skillup-chance 04, owner 2026-12-14). For cost, unpriced recipes then gray last. Ties
-- keep name order. entries: {name=..., craftable=..., values=SortValues(...)}; sorted in place.
local COLOUR_RANK={orange=0,yellow=1,green=2,gray=3,capped=3}
local UNKNOWN_CHANCE=4
function Progression.ShownPercent(chance) return math.floor(chance*100+0.5) end
function Progression.SortEntries(entries, mode)
    local function key(entry)
        local v=entry.values or {}
        if mode=='chance' then
            if v.chance==nil then return UNKNOWN_CHANCE,0 end
            if v.chance<=0 then return COLOUR_RANK.gray,0 end
            return COLOUR_RANK[v.kind] or COLOUR_RANK.yellow,-Progression.ShownPercent(v.chance)
        elseif mode=='cost' then
            if v.chance~=nil and v.chance<=0 then return 2,0 end
            if v.costPerPoint==nil then return 1,0 end
            return 0,v.costPerPoint
        elseif mode=='profit' then
            if v.profit==nil then return 1,0 end
            return 0,-v.profit
        end
        return 0,0
    end
    table.sort(entries,function(a,b)
        local ag,av=key(a)
        local bg,bv=key(b)
        if ag~=bg then return ag<bg end
        if av~=bv then return av<bv end
        -- Same shown percent: craftable first (skillup-chance 04). Not among unknown chances (red, unlearned).
        -- "not x ~= not y" compares the two as booleans, so nil and false count alike.
        if mode=='chance' and ag<UNKNOWN_CHANCE and not a.craftable~=not b.craftable then return a.craftable==true end
        return tostring(a.name or '')<tostring(b.name or '')
    end)
    return entries
end

local function totals(result, amounts, state)
    if not amounts or not next(amounts) then return end
    local all, purchase, some, missing, unpriced, unpricedMissing=0,0,false,0,0,0
    local commonSource
    for itemID, perCraft in pairs(amounts) do
        if number(itemID,1) and number(perCraft,1) then
            local needed=perCraft*result.quantity
            local inventory=state and state.inventory
            local have=inventory and inventory[itemID]
            if have==nil then have=read(C_Item and C_Item.GetItemCount or GetItemCount,itemID,false) end
            have=number(have,0)
            local absent=have and math.max(0,needed-have)
            local price,source,ageDays=reagentPrice(itemID,state)
            result.reagents[#result.reagents+1]={itemID=itemID,perCraft=perCraft,needed=needed,have=have,
                missing=absent,unitCopper=price,priceSource=source,priceAgeDays=ageDays}
            if price then
                some=true
                all=all+needed*price
                if not commonSource then commonSource=source elseif commonSource~=source then commonSource='combined quotes' end
            else unpriced=unpriced+1 end
            if not absent or absent>0 then
                missing=missing+1
                if absent and price then purchase=purchase+absent*price else unpricedMissing=unpricedMissing+1 end
            end
        else
            unpriced,unpricedMissing=unpriced+1,unpricedMissing+1
        end
    end
    table.sort(result.reagents,function(a,b)return a.itemID<b.itemID end)
    if #result.reagents==0 then return end
    result.costSource=commonSource
    result.unpricedReagents=unpriced
    result.unpricedMissingReagents=unpricedMissing
    result.missingReagents=missing
    result.partialCostCopper=some and math.ceil(all) or nil
    result.costCopper=unpriced==0 and math.ceil(all) or nil
    result.missingCostCopper=unpricedMissing==0 and math.ceil(purchase) or nil
end

-- Cost is the gross input estimate for the given quantity, in copper. Missing cost
-- deducts only bags. Per-skill-point cost is an estimate from one craft's odds now.
function Progression.Describe(recipe, state, targetSkill, quantity)
    local id=recipeID(recipe)
    if not id then return end
    local E=ns.Forever
    local record=E and E.recipes and E.recipes[id]
    if type(recipe)~='table' then recipe=record or {} end
    if not state then state=E and E.state end
    local base,rank,cap=professionRank(state,recipe.profession or record and record.profession)
    local threshold,chanceSource=Progression.Thresholds(id)
    local chance=Progression.SkillChance(threshold,rank)
    local capped=base and cap and base>=cap or false
    if capped and (recipe.known==true or record and record.known==true or read(E and E.Known,record or recipe)==true) then
        chance,chanceSource=0,'Train the next profession rank'
    end
    local info=C_TradeSkillUI and read(C_TradeSkillUI.GetRecipeInfo,id)
    local skillUps=type(info)=='table' and number(info.numSkillUps,1) or threshold and threshold.skillUps
    local result={recipeID=id,rank=rank,baseRank=base,cap=cap,capped=capped,targetSkill=number(targetSkill,1),
        chancePercent=chance and chance*100,chanceSource=chance and chanceSource,skillUps=skillUps,
        quantity=math.floor(number(quantity,1) or 1),reagents={}}
    totals(result,reagentAmounts(recipe,id),state)
    if result.costCopper and chance and chance>0 and skillUps then
        result.costPerSkillCopper=math.ceil(result.costCopper/(result.quantity*chance*skillUps))
    end
    return result
end
