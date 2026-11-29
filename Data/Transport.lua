local ADDON, OFA = ...
-- Where you take a boat, zeppelin, tram or skycutter: departures["from:to"] = { x, y, place } in the zone "from".
-- The arrow takes you there when the step is in another zone reached by that transport.
-- Zephras Isle and Southshore: the dockmasters of the quest database (Questie Forever). The others: the classic
-- docks and towers, approximate (a few yards): the arrow gets you to the pier, the ship is in sight from there.
OFA.Departures = {
  -- Zephras Isle skycutters (Valanaar): High Order dock -> Stormwind, Windshapers dock -> Mulgore
  ["16593:1519"] = { 65.71, 83.26, "High Order dock" },
  ["16593:215"] = { 58.05, 80.44, "Windshapers dock" },
  -- Southshore (Hillsbrad): boats to Menethil and Auberdine
  ["267:11"] = { 50.69, 68.57, "Southshore dock" },
  ["267:148"] = { 50.69, 68.57, "Southshore dock" },
  -- Menethil Harbor (Wetlands)
  ["11:148"] = { 4.6, 57.1, "Menethil Harbor" },
  ["11:267"] = { 4.6, 57.1, "Menethil Harbor" },
  ["11:15"] = { 5.0, 63.4, "Menethil Harbor" },
  -- Auberdine (Darkshore)
  ["148:141"] = { 33.0, 40.3, "Auberdine dock" },
  ["148:11"] = { 32.4, 43.8, "Auberdine dock" },
  ["148:267"] = { 32.4, 43.8, "Auberdine dock" },
  -- Rut'theran Village (Teldrassil)
  ["141:148"] = { 54.9, 96.8, "Rut'theran dock" },
  -- Theramore (Dustwallow Marsh)
  ["15:11"] = { 71.6, 56.4, "Theramore dock" },
  -- Ratchet (The Barrens) and Booty Bay (Stranglethorn)
  ["17:33"] = { 63.7, 38.6, "Ratchet dock" },
  ["33:17"] = { 25.9, 73.1, "Booty Bay dock" },
  -- zeppelin towers: Durotar (outside Orgrimmar), Tirisfal (outside Undercity), Grom'gol
  ["14:1497"] = { 50.8, 13.6, "zeppelin tower" },
  ["14:33"] = { 50.8, 13.6, "zeppelin tower" },
  ["85:1637"] = { 60.8, 58.8, "zeppelin tower" },
  ["85:33"] = { 60.8, 58.8, "zeppelin tower" },
  ["33:1637"] = { 31.6, 29.2, "Grom'gol tower" },
  ["33:1497"] = { 31.6, 29.2, "Grom'gol tower" },
}
