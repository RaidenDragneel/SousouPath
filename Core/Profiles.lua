local ADDON, OFA = ...
-- maxOver: max quest level = player level + maxOver
-- skipFrac: drop quests below this fraction of the median value (0 = do everything)
-- keepFrac: an "on the way" quest joins the bundle if it yields at least this fraction of the bundle
-- chainBonus: value bonus if the quest unlocks a follow-up
-- useDungeons: the planner puts dungeon bundles in the route
-- A single path: you pick the zones and the route optimizes itself (XP/time). Dungeons and class quests are
-- part of the route (essential to level fast).
-- maxOver: max quest level = player level + maxOver
-- skipFrac: drop quests below this fraction of the median value (0 = do everything)
-- keepFrac: an "on the way" quest joins the bundle if it yields at least this fraction of the bundle
-- chainBonus / activeBonus / classBonus: weights for chains, quests already in the log and class quests
-- trainBonus: weight of class quests up to level 30 (they teach abilities: forms, totems, pets, stances)
-- dungeonWeight: weight of the dungeon bundle (mob XP and loot are not estimated by the DB); TO TUNE
OFA.Profiles = {
  route = {
    key = "route", name = "Route",
    maxOver = 2, skipFrac = 0, keepFrac = 0.25, chainBonus = 0.20, activeBonus = 1.60, classBonus = 2.00, trainBonus = 5.00,
    useDungeons = true, dungeonWeight = 1.35, dungeonMinQuests = 2,
  },
}

-- max level: SousouPath is for LEVELING; at the cap it stops planning
OFA.MAX_LEVEL = 60

-- starting zone and faction by race (Blizzard raceID): 1 Human, 2 Orc, 3 Dwarf, 4 Night Elf,
-- 5 Undead, 6 Tauren, 7 Gnome, 8 Troll
OFA.RaceStart = { [1] = 12, [2] = 14, [3] = 1, [4] = 141, [5] = 85, [6] = 215, [7] = 1, [8] = 14 }
OFA.RaceFaction = { [1] = "A", [2] = "H", [3] = "A", [4] = "A", [5] = "H", [6] = "H", [7] = "A", [8] = "H" }
-- faction of the current character ("A"/"H"); set by Main at startup
OFA.PlayerFaction = nil

-- race bits (Questie masks). New Forever races ("Skyborne") have their own bits: 2^32 Alliance, 2^33 Horde.
-- Vanilla clients (WoW Forever 1.60.1) do NOT return a numeric race id from UnitRace; only the english
-- token is reliable. Resolve the Blizzard race id (1-8) from that token, falling back to a numeric 3rd return.
OFA.RaceToken = {
  Skyborne = 95,
  Human = 1, Orc = 2, Dwarf = 3, NightElf = 4, Scourge = 5, Undead = 5, Tauren = 6, Gnome = 7, Troll = 8,
}
function OFA.RaceID()
  if not UnitRace then return OFA.simRace end      -- offline simulations (tests)
  local _, token, num = UnitRace("player")
  local id = token and OFA.RaceToken[token]
  if id then return id end
  if type(num) == "number" and num >= 1 then return num end   -- e.g. 95 = Skyborne (Forever)
  return nil
end

function OFA.RaceBit(raceID, faction)
  if raceID and raceID >= 1 and raceID <= 8 then return 2 ^ (raceID - 1) end
  if faction == "H" then return 2 ^ 33 end
  return 2 ^ 32
end

-- selectable zones (not hubs) of the given faction (default: the character's), sorted by level
function OFA.ZoneList(faction)
  faction = faction or OFA.PlayerFaction
  local list = {}
  for area, Z in pairs(OFA.Zones) do
    if not Z.hub and (not faction or Z.faction == "B" or Z.faction == faction)
       and (not Z.race or Z.race == OFA.RaceID()) then
      list[#list + 1] = { area = area, name = Z.name, min = Z.min, max = Z.max, faction = Z.faction }
    end
  end
  table.sort(list, function(a, b)
    if a.min ~= b.min then return a.min < b.min end
    return a.area < b.area
  end)
  return list
end

-- Accordion bands: a zone sits in the band of its TYPICAL level (the center of its range),
-- so Ashenvale (18-30, center 24) is in 20-30 and not in 1-20.
OFA.ZoneBands = {
  { key = 1, label = "Levels 1 - 20", hi = 20 },
  { key = 2, label = "Levels 20 - 30", hi = 30 },
  { key = 3, label = "Levels 30 - 45", hi = 45 },
  { key = 4, label = "Levels 45 - 60", hi = 61 },
}
function OFA.ZoneBand(z)
  local center = (z.min + z.max) / 2
  for _, b in ipairs(OFA.ZoneBands) do
    if center < b.hi then return b.key end
  end
  return #OFA.ZoneBands
end
