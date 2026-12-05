-- Holiday list: every holiday and event quest, by the Holiday it belongs to. GF's one list of what counts as a
-- holiday quest: the quest planner reads it in game, and the offline ring builder reads this file to keep these
-- quests off Zone rings. Terms: Holiday (a yearly holiday, the Darkmoon Faire, the Stranglethorn Fishing
-- Extravaganza or Scourge Invasion).
-- liveProof: quests the calendar can't show (gifts, short windows, events with no calendar entry). GF offers them
-- only once the game proves they're live (an open quest window or quest list), never from the calendar alone.
local _, ns = ...
ns.HolidayQuestData = {
 holidays = {
  ["Lunar Festival"] = {
   8619,8635,8636,8642,8643,8644,8645,8646,8647,8648,8649,8650,8651,8652,
   8653,8654,8670,8671,8672,8673,8674,8675,8676,8677,8678,8679,8680,8681,
   8682,8683,8684,8685,8686,8688,8713,8714,8715,8716,8717,8718,8719,8720,
   8721,8722,8723,8724,8725,8726,8727,8862,8863,8864,8865,8866,8867,8868,
   8870,8871,8872,8873,8874,8875,8876,8877,8878,8879,8880,8881,8882,8883,
   98977,98983,
  },
  ["Love is in the Air"] = {
   8897,8898,8899,8900,8901,8902,8903,8904,8979,8980,8981,8982,8983,8984,
   8993,9024,9025,9026,9027,9028,9029,
  },
  ["Children's Week"] = {
   171,172,558,910,911,915,925,1468,1479,1558,1687,1800,4822,5502,
  },
  ["Midsummer Fire Festival"] = {
   9319,9322,9323,9324,9325,9326,9330,9331,9332,9339,9365,9367,9368,9386,
   9388,9389,
  },
  ["Harvest Festival"] = {
   8149,8150,
  },
  ["Hallow's End"] = {
   1657,1658,8311,8312,8322,8353,8354,8355,8356,8357,8358,8359,8360,8373,
   8409,
  },
  ["Feast of Winter Veil"] = {
   6961,6962,6963,6964,6983,6984,7021,7022,7023,7024,7025,7042,7043,7045,
   7061,7062,7063,8744,8746,8762,8763,8767,8768,8769,8788,8799,8803,8827,
   8828,8860,8861,79482,79483,79492,79495,79637,99145,
  },
  ["Darkmoon Faire"] = {
   7881,7882,7883,7884,7885,7889,7890,7891,7892,7893,7894,7895,7896,7897,
   7898,7899,7900,7901,7902,7903,7905,7907,7926,7927,7928,7929,7930,7931,
   7932,7933,7934,7935,7936,7937,7938,7939,7940,7941,7942,7943,7944,7945,
   7946,7981,8222,8223,
  },
  ["Stranglethorn Fishing Extravaganza"] = {
   8193,8194,8221,8224,8225,8228,8229,97065,97066,97067,
  },
  ["Scourge Invasion"] = {
   9085,9094,9153,9154,9247,9260,9261,9262,9263,9264,9265,9292,9295,9299,
   9300,9301,9302,9304,9310,9317,9318,9320,9321,9333,9334,9335,9336,9337,
   9341,9343,
  },
 },
 liveProof = {
  [7930]=true,[7931]=true,[7932]=true,[7933]=true,[7934]=true,[7935]=true,[7936]=true,[7940]=true,[7981]=true,[8228]=true,
  [8229]=true,[8744]=true,[8767]=true,[8768]=true,[8769]=true,[8788]=true,[8803]=true,[8860]=true,[8861]=true,[9085]=true,
  [9094]=true,[9153]=true,[9154]=true,[9247]=true,[9260]=true,[9261]=true,[9262]=true,[9263]=true,[9264]=true,[9265]=true,
  [9292]=true,[9295]=true,[9299]=true,[9300]=true,[9301]=true,[9302]=true,[9304]=true,[9310]=true,[9317]=true,[9318]=true,
  [9320]=true,[9321]=true,[9333]=true,[9334]=true,[9335]=true,[9336]=true,[9337]=true,[9341]=true,[9343]=true,[97065]=true,
  [97066]=true,[97067]=true,[98977]=true,[98983]=true,[99145]=true,
 },
 -- The Holidays in the order players see them (GF's options page): the yearly holidays through the year, then the
 -- Darkmoon Faire, the Fishing Extravaganza and Scourge Invasion.
 order = {
  "Lunar Festival","Love is in the Air","Children's Week","Midsummer Fire Festival","Harvest Festival","Hallow's End",
  "Feast of Winter Veil","Darkmoon Faire","Stranglethorn Fishing Extravaganza","Scourge Invasion",
 },
}
