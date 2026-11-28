local ADDON, OFA = ...
local P = {}
OFA.ZonePicker = P


-- Candidate zones to widen the selection when quests run out: your faction, in level range
-- (a bit more lenient), not already chosen, sorted by travel from the nearest chosen zone.
function P.Expand(ctx)
  local lvl = ctx.level
  local out = {}
  for _, z in ipairs(OFA.ZoneList(ctx.faction)) do
    if not ctx.zones[z.area] and lvl >= z.min - 4 and lvl <= z.max + 3 then
      local best
      for sel in pairs(ctx.zones) do
        local t = OFA.Router.zoneTravel(sel, z.area)
        if not best or t < best then best = t end
      end
      out[#out + 1] = { area = z.area, t = best or 0, gap = math.abs((z.min + z.max) / 2 - lvl) }
    end
  end
  table.sort(out, function(a, b)
    local sa, sb = a.t / 300 + a.gap, b.t / 300 + b.gap
    if sa ~= sb then return sa < sb end
    return a.area < b.area
  end)
  local list = {}
  for i = 1, math.min(4, #out) do list[i] = out[i].area end
  return list
end

-- Plan with automatic widening: if the chosen zones have nothing left (or too little), adds (for the plan only,
-- without touching the user's choice) the candidate zone that gives the best XP/hour. ctx.autoZone flags it.
function P.PlanAuto(ctx, maxSteps, allowAuto)
  ctx.autoZone = nil
  local plan = OFA.Router.Plan(ctx, maxSteps)
  if not allowAuto or plan.capped then return plan end
  -- "dry": nothing to do, or what is left in the chosen zones is not enough for a decent level
  local need = (OFA.XP.toNext[ctx.level] or 1e9) * 0.35
  local function rate(p) return (p.xp or 0) / math.max(p.seconds or 0, 600) end
  if #plan.steps > 0 and (plan.xp or 0) >= need then return plan end
  local base, best, bestZ = ctx.zones, nil, nil
  for _, z in ipairs(P.Expand(ctx)) do
    local zs = OFA.Util.copy(base)
    zs[z] = true
    ctx.zones = zs
    local p = OFA.Router.Plan(ctx, maxSteps)
    if #p.steps > 0 and (not best or rate(p) > rate(best)) then best, bestZ = p, z end
  end
  ctx.zones = base
  if best and (#plan.steps == 0 or rate(best) > rate(plan) * 1.5) then
    ctx.autoZone = bestZ
    return best
  end
  return plan
end

-- RECOMMENDED 1-60 path: the zones of a typical leveling for the race (the route then orders them by XP/time).
-- Does not depend on the current level: it is the list of zones you want to do over the whole path.
P.PATHS = {
  -- Human: Eastern Kingdoms, then Tanaris/Un'Goro and the Plaguelands
  [1] = { 12, 40, 44, 10, 11, 45, 33, 3, 47, 440, 490, 28, 139, 46, 618, 1377 },
  -- Dwarf / Gnome: Dun Morogh, Loch Modan, then like the Eastern Alliance
  [3] = { 1, 38, 11, 44, 10, 45, 33, 3, 51, 47, 440, 490, 28, 139, 46, 618, 1377 },
  -- Night Elf: all of Kalimdor
  [4] = { 141, 148, 331, 406, 405, 357, 400, 15, 440, 490, 361, 618, 1377 },
  -- Orc / Troll: Durotar, Barrens and Kalimdor, then Stranglethorn
  [2] = { 14, 17, 406, 331, 400, 405, 15, 33, 357, 440, 490, 361, 618, 1377, 28, 139 },
  -- Tauren
  [6] = { 215, 17, 406, 400, 405, 15, 357, 440, 490, 361, 618, 1377, 28, 139 },
  -- Undead: Tirisfal, Silverpine, Hillsbrad and the Eastern Kingdoms
  [5] = { 85, 130, 267, 45, 33, 8, 3, 47, 440, 490, 28, 139, 46, 618, 1377 },
}
P.PATHS[7] = P.PATHS[3]      -- Gnome like Dwarf
P.PATHS[8] = P.PATHS[2]      -- Troll like Orc
-- new Forever races (Skyborne: Zephras Isle, then Stormwind or Mulgore): their start zone + the classic path of
-- their faction from level 10, without the other races' starting zones
P.DEFAULT = {
  A = { 40, 44, 10, 11, 45, 33, 3, 47, 440, 490, 28, 139, 46, 618, 1377 },
  H = { 17, 406, 331, 400, 405, 15, 33, 357, 440, 490, 361, 618, 1377, 28, 139 },
}

-- starting zones and the races that start there (for the warning when you pick another race's start)
P.START_OF = { [12] = "Human", [1] = "Dwarf and Gnome", [141] = "Night Elf", [14] = "Orc and Troll", [215] = "Tauren",
  [85] = "Undead", [16593] = "Skyborne" }

-- selected starting zones of OTHER races: { { area, name, race } }. They stay selectable: the route includes them,
-- but the trip there (and some quests chains) are made for those races.
function P.ForeignStarts(zones, raceID)
  local own = {}
  if raceID and OFA.RaceStart[raceID] then own[OFA.RaceStart[raceID]] = true end
  for z, Z in pairs(OFA.Zones) do if Z.race and Z.race == raceID then own[z] = true end end
  local out = {}
  for z, on in pairs(zones or {}) do
    if on and P.START_OF[z] and not own[z] and OFA.Zones[z] then
      out[#out + 1] = { area = z, name = OFA.Zones[z].name, race = P.START_OF[z] }
    end
  end
  table.sort(out, function(a, b) return a.name < b.name end)
  return out
end

-- level (optional): zones whose whole range is below it are left out (nothing to level there any more)
function P.Useful(Z, level)
  return not level or (Z.max or 60) >= level
end

function P.Path(raceID, faction, level)
  faction = faction or OFA.RaceFaction[raceID or 0] or OFA.PlayerFaction or "A"
  local list = P.PATHS[raceID or 0]
  if not list then
    -- new Forever races: their own start zone (if we have it) + the faction's classic path
    list = {}
    for z, Z in pairs(OFA.Zones) do if Z.race and Z.race == raceID then list[#list + 1] = z end end
    for _, z in ipairs(P.DEFAULT[faction] or {}) do list[#list + 1] = z end
  end
  local set = {}
  if list then
    for _, z in ipairs(list) do
      local Z = OFA.Zones[z]
      if Z and (Z.faction == "B" or Z.faction == faction) and P.Useful(Z, level) then set[z] = true end
    end
  end
  if next(set) == nil then
    -- nothing left on the path (e.g. a high level): all the faction's zones still useful
    for _, z in ipairs(OFA.ZoneList(faction)) do
      if P.Useful(OFA.Zones[z.area] or z, level) then set[z.area] = true end
    end
  end
  return set
end
