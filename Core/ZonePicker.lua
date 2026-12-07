local ADDON, OFA = ...
local P = {}
OFA.ZonePicker = P


-- Candidate zones to widen the selection when quests run out: your faction, in level range
-- (a bit more lenient), not already chosen, sorted by travel from the nearest chosen zone.
local computed   -- the recommended path of a race (below)

function P.Expand(ctx)
  local lvl = ctx.level
  local out = {}
  -- never another race's starting zone (an undead sent to the Valley of Trials at level 2): its quests are made for
  -- that race and the trip there is long; you can still pick it yourself in the Zones tab
  local race = OFA.simRace or (OFA.RaceID and OFA.RaceID())
  local foreign = {}
  for _, f in ipairs(P.ForeignStarts(P.START_OF, race)) do foreign[f.area] = true end
  -- what the player picked says where they want to be: the zones of the recommended path and the continents of
  -- their zones come first, and a zone already added for them earlier in the route is kept (no hopping between
  -- a new zone at every plan)
  local recommended, conts = {}, {}
  for _, z in ipairs(computed(race, ctx.faction) or {}) do recommended[z] = true end
  for z in pairs(ctx.zones) do if OFA.Zones[z] then conts[OFA.Zones[z].cont] = true end end
  local kept = ctx.autoKeep or {}
  for _, z in ipairs(OFA.ZoneList(ctx.faction)) do
    if not ctx.zones[z.area] and not foreign[z.area] and lvl >= z.min - 4 and lvl <= z.max + 3 then
      local best
      for sel in pairs(ctx.zones) do
        local t = OFA.Router.zoneTravel(sel, z.area)
        if not best or t < best then best = t end
      end
      local Z = OFA.Zones[z.area]
      local score = (best or 0) / 300 + math.abs((z.min + z.max) / 2 - lvl)
      if kept[z.area] then score = score - 8 end
      if recommended[z.area] then score = score - 4 end
      if Z and not conts[Z.cont] then score = score + 4 end
      out[#out + 1] = { area = z.area, score = score }
    end
  end
  table.sort(out, function(a, b)
    if a.score ~= b.score then return a.score < b.score end
    return a.area < b.area
  end)
  local list = {}
  for i = 1, math.min(4, #out) do list[i] = out[i].area end
  return list
end

-- Plan with automatic widening: if the chosen zones have nothing left (or too little), adds (for the plan only,
-- without touching the user's choice) the candidate zone that gives the best XP/hour. ctx.autoZone flags it.
function P.PlanAuto(ctx, maxSteps, allowAuto)
  ctx.autoZone, ctx.autoAdd = nil, nil
  local plan = OFA.Router.Plan(ctx, maxSteps)
  if not allowAuto or plan.capped then return plan end
  -- "dry": nothing to do, or what is left in the chosen zones is not enough for a decent level
  local need = (OFA.XP.toNext[ctx.level] or 1e9) * 0.35
  local function rate(p) return (p.xp or 0) / math.max(p.seconds or 0, 600) end
  if #plan.steps > 0 and (plan.xp or 0) >= need then return plan end
  local base, best, bestAdd, bestR = ctx.zones, nil, nil, nil
  local kept = ctx.autoKeep or {}
  -- the options: one zone more (the best candidates), or all the zones of the recommended path for your level
  -- at once (what the route would use with no choice at all: proven zones, no hopping between single ones)
  local options = {}
  for _, z in ipairs(P.Expand(ctx)) do options[#options + 1] = { z } end
  local race = OFA.simRace or (OFA.RaceID and OFA.RaceID())
  local rec = {}
  for _, z in ipairs(computed(race, ctx.faction) or {}) do
    local Z = OFA.Zones[z]
    if Z and not base[z] and not kept[z] and ctx.level >= (Z.min or 1) - 4 and ctx.level <= (Z.max or 60) + 3 then
      rec[#rec + 1] = z
    end
  end
  if #rec > 1 then options[#options + 1] = rec end
  for _, add in ipairs(options) do
    local zs = OFA.Util.copy(base)
    for k in pairs(kept) do zs[k] = true end
    for _, z in ipairs(add) do zs[z] = true end
    ctx.zones = zs
    local p = OFA.Router.Plan(ctx, maxSteps)
    local r = rate(p) * ((#add == 1 and kept[add[1]]) and 1.25 or 1)   -- a zone you are already in wins a near tie
    if #p.steps > 0 and (not best or r > bestR) then best, bestAdd, bestR = p, add, r end
  end
  ctx.zones = base
  if best and (#plan.steps == 0 or rate(best) > rate(plan) * 1.5) then
    ctx.autoKeep = kept
    for _, z in ipairs(bestAdd) do kept[z] = true end
    ctx.autoZone, ctx.autoAdd = bestAdd[1], bestAdd
    return best
  end
  return plan
end

-- RECOMMENDED 1-60 path: computed by the route builder (Data/Paths.lua, tools/make_paths.py): the zones a whole
-- route really uses when it may pick any zone of the faction. A race without a computed path (a new one) gets its
-- own start zone + the path of its faction without the other races' starting zones.
computed = function(raceID, faction)
  local byRace = OFA.RecommendedPaths and OFA.RecommendedPaths[raceID or 0]
  if byRace and byRace[faction] then return byRace[faction] end
  local list = {}
  for z, Z in pairs(OFA.Zones) do if Z.race and Z.race == raceID then list[#list + 1] = z end end
  local base = OFA.RecommendedPaths and OFA.RecommendedPaths[faction == "H" and 2 or 1]
  for _, z in ipairs((base and base[faction]) or {}) do
    if not P.START_OF[z] then list[#list + 1] = z end
  end
  return list
end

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
  local list = computed(raceID, faction)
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
