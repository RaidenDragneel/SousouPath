local ADDON, OFA = ...
-- Where you take a boat, zeppelin or skycutter: departures["from:to"] = { x, y, place [, zone] }, in the zone "from"
-- (or in the given zone: a zeppelin tower outside a capital).
-- The arrow takes you there when the step is in another zone reached by that transport.
-- From the quest database (Questie Forever): Zephras Isle and Southshore (dockmasters), Stormwind Harbor (the
-- dockhands), Powderfuse Port in Riverglades (the boat captains), Auberdine (the "Boat to ..." signs). The others:
-- the classic docks and towers, approximate (a few yards): the arrow gets you to the pier, the ship is in sight.
OFA.Departures = {
  -- Zephras Isle skycutters (Valanaar): High Order dock -> Stormwind, Windshapers dock -> Mulgore
  ["16593:1519"] = { 65.71, 83.26, "High Order dock" },
  ["16593:215"] = { 58.05, 80.44, "Windshapers dock" },
  -- Stormwind Harbor: boats to Auberdine and Menethil
  ["1519:148"] = { 20.04, 25.45, "Stormwind Harbor" },
  ["1519:11"] = { 20.04, 25.45, "Stormwind Harbor" },
  -- Powderfuse Port (Riverglades): boat to Steamwheedle Port, Tanaris
  ["16591:440"] = { 91.24, 39.75, "Powderfuse Port" },
  -- Southshore (Hillsbrad): boats to Menethil and Auberdine
  ["267:11"] = { 50.69, 68.57, "Southshore dock" },
  ["267:148"] = { 50.69, 68.57, "Southshore dock" },
  -- Menethil Harbor (Wetlands)
  ["11:148"] = { 4.6, 57.1, "Menethil Harbor" },
  ["11:267"] = { 4.6, 57.1, "Menethil Harbor" },
  ["11:15"] = { 5.0, 63.4, "Menethil Harbor" },
  -- Auberdine (Darkshore)
  ["148:141"] = { 32.71, 41.78, "Auberdine dock" },
  ["148:11"] = { 32.71, 41.78, "Auberdine dock" },
  ["148:267"] = { 32.71, 41.78, "Auberdine dock" },
  ["148:1519"] = { 32.71, 41.78, "Auberdine dock" },
  -- Rut'theran Village (Teldrassil)
  ["141:148"] = { 54.9, 96.8, "Rut'theran dock" },
  -- Theramore (Dustwallow Marsh)
  ["15:11"] = { 71.6, 56.4, "Theramore dock" },
  -- Ratchet (The Barrens) and Booty Bay (Stranglethorn)
  ["17:33"] = { 63.7, 38.6, "Ratchet dock" },
  ["33:17"] = { 25.9, 73.1, "Booty Bay dock" },
  -- zeppelin towers (the zeppelin masters of the quest database): Durotar outside Orgrimmar, Tirisfal outside
  -- Undercity, Grom'gol. The 4th value is the zone of the tower when you leave from the city map.
  ["14:1497"] = { 50.82, 13.54, "zeppelin tower (Frezza)" },
  ["1637:1497"] = { 50.82, 13.54, "zeppelin tower (Frezza)", 14 },
  ["14:33"] = { 50.69, 12.89, "zeppelin tower (Snurk Bucksquick)" },
  ["1637:33"] = { 50.69, 12.89, "zeppelin tower (Snurk Bucksquick)", 14 },
  ["85:1637"] = { 60.74, 58.87, "zeppelin tower (Zapetta)" },
  ["1497:1637"] = { 60.74, 58.87, "zeppelin tower (Zapetta)", 85 },
  ["85:33"] = { 61.78, 59.18, "zeppelin tower (Hin Denburg)" },
  ["1497:33"] = { 61.78, 59.18, "zeppelin tower (Hin Denburg)", 85 },
  ["33:1637"] = { 31.6, 29.2, "Grom'gol tower" },
  ["33:1497"] = { 31.6, 29.2, "Grom'gol tower" },
  -- Steamwheedle Port (Tanaris): boat to Powderfuse Port, Riverglades
  ["440:16591"] = { 66.2, 23.33, "Steamwheedle Port" },
  -- Menethil: boat to Stormwind Harbor
  ["11:1519"] = { 4.6, 57.1, "Menethil Harbor" },
}
