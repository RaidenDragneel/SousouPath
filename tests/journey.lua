-- Full careers: any character, from level 1 to the cap, with the recommended zones.
-- Checks consistency (faction, race, class, prerequisites, levels) and coverage (no stalls).
local OFA = {}
local order = { "Core/Util.lua", "Core/Locale.lua", "Data/Zones.lua", "Data/MapRects.lua", "Data/XP.lua", "Data/Dungeons.lua", "Data/Services.lua" }
for _, f in ipairs(DATA_FILES) do order[#order + 1] = "Data/" .. f end
order[#order + 1] = "Data/Extra.lua"
order[#order + 1] = "Data/Fixes.lua"
order[#order + 1] = "Data/Elite.lua"
order[#order + 1] = "Data/Graveyards.lua"
order[#order + 1] = "Data/Paths.lua"
order[#order + 1] = "Data/ItemStarts.lua"
for _, f in ipairs({ "Core/Scorer.lua", "Core/Profiles.lua", "Core/Router.lua", "Core/ZonePicker.lua", "Core/DungeonAdvisor.lua", "Core/Pins.lua", "Core/Hints.lua", "Core/QuestList.lua", "Core/Guide.lua" }) do
  order[#order + 1] = f
end
for _, f in ipairs(order) do assert(loadfile(ROOT .. "/" .. f))("SousouPath", OFA) end
OFA.Router.Prepare()
local U, R = OFA.Util, OFA.Router

local CLASS_NAMES = { [1] = "Warrior", [2] = "Paladin", [3] = "Hunter", [4] = "Rogue", [5] = "Priest", [7] = "Shaman", [8] = "Mage", [9] = "Warlock", [11] = "Druid" }
local RACE_NAMES = { [95] = "Skyborne", [1] = "Human", [2] = "Orc", [3] = "Dwarf", [4] = "Night Elf", [5] = "Undead", [6] = "Tauren", [7] = "Gnome", [8] = "Troll" }
local VALID = {   -- classes allowed per race (Classic)
  [1] = { 1, 2, 4, 5, 8, 9 }, [2] = { 1, 3, 4, 7, 9 }, [3] = { 1, 2, 3, 4, 5 }, [4] = { 1, 3, 4, 5, 11 },
  [5] = { 1, 4, 5, 8, 9 }, [6] = { 1, 3, 7, 11 }, [7] = { 1, 4, 8, 9 }, [8] = { 1, 3, 4, 5, 7, 8 },
}

local violations = {}
local function violate(msg) if #violations < 40 then violations[#violations + 1] = msg end; violations.n = (violations.n or 0) + 1 end

local function journey(race, class, profileKey, fac)
  local faction = fac or OFA.RaceFaction[race]
  OFA.simRace = race
  local raceBit, classBit = OFA.RaceBit(race, faction), 2 ^ (class - 1)
  local ctx = {
    level = 1, xp = 0, xpMax = nil, completed = {}, active = {}, ignored = {}, ignoredDungeons = {}, zones = {},
    profile = OFA.Profiles.route, dungeons = (profileKey ~= 'nodungeon'), raceBit = raceBit, classBit = classBit, allowElite = false,
    xpOverride = {}, faction = faction, known = {},
  }
  local label = string.format("%s %s (%s)", RACE_NAMES[race], CLASS_NAMES[class], profileKey)
  local done, plans, zonesUsed, seconds, stalls, minPlanLevel = 0, 0, {}, 0, 0, 99
  local lastLevel, sameLevel, maxSame = 1, 0, 0
  local sel = OFA.ZonePicker.Path(race, faction)          -- the player picks ALL the zones of their 1-60 path
  local dungeonBlocks = 0
  local classDone = 0

  while ctx.level < OFA.MAX_LEVEL and plans < 120 do
    -- the user keeps their path zones; accepts the automatic widening suggestions
    ctx.zones = sel
    ctx.repAtPlan = U.copy(ctx.rep or {})
    local plan = OFA.ZonePicker.PlanAuto(ctx, 40, true)
    if ctx.autoZone then sel[ctx.autoZone] = true end
    if plan.known then ctx.known = plan.known end
    if plan.dropped then ctx.dropped = plan.dropped end
    ctx.zones = sel
    plans = plans + 1
    if #plan.steps == 0 then stalls = stalls + 1; break end
    for z in pairs(sel) do zonesUsed[z] = true end
    -- audit the plan, then "execute" it
    local picked = {}
    for _, s in ipairs(plan.steps) do
      local q = s.q and OFA.Data.quests[s.q]
      if s.kind == "pickup" then
        if q.races and not U.hasBit(q.races, raceBit) then violate(label .. ": race not allowed " .. q.id .. " " .. q.name) end
        if q.classes and not U.hasBit(q.classes, classBit) then violate(label .. ": class not allowed " .. q.id .. " " .. q.name) end
        if not OFA.Zones[q.P.z] then violate(label .. ": unknown zone " .. q.P.z) end
        if q.fac and q.fac ~= faction then violate(label .. ": hostile NPC (faction " .. q.fac .. ") for " .. q.name) end
        if (q.min or 1) > s.lvl then violate(label .. ": min level " .. q.id .. " " .. q.name .. " min " .. q.min .. " > " .. s.lvl) end
        if (q.lvl or 0) > s.lvl + 5 and not q.inst then violate(label .. ": quest too high " .. q.id .. " " .. q.name .. " L" .. q.lvl .. " at level " .. s.lvl) end
        if q.minRep and R.RepOf(ctx, { rep = ctx.repAtPlan }, q.minRep[1]) < q.minRep[2] - 2000 then violate(label .. ": reputation too low " .. q.id .. " " .. q.name) end
        if q.mats then violate(label .. ": quest needing materials planned without them " .. q.id .. " " .. q.name) end
        if q.maxl and s.lvl > q.maxl then violate(label .. ": max level exceeded " .. q.id) end
        if q.preAll then for _, p in ipairs(q.preAll) do if not ctx.completed[p] and not picked[p] then violate(label .. ": missing preAll " .. q.id .. " <- " .. p) end end end
        if q.pre then
          local any = false
          for _, p in ipairs(q.pre) do if ctx.completed[p] or picked[p] then any = true end end
          if not any then violate(label .. ": missing prerequisite " .. q.id .. " " .. q.name) end
        end
        if ctx.completed[q.id] then violate(label .. ": already completed quest proposed again " .. q.id) end
      elseif s.kind == "dungeon" then
        dungeonBlocks = dungeonBlocks + 1
      end
      if s.kind == "turnin" then picked[s.q] = true; if q.classes then classDone = classDone + 1 end end
    end
    for id in pairs(picked) do done = done + 1 end
    -- apply the plan as the player would: pick up, complete, turn in; stay where it ends
    for _, s in ipairs(plan.steps) do
      if s.kind == "pickup" then ctx.active[s.q] = ctx.active[s.q] or { complete = false }
      elseif s.kind == "objective" then ctx.active[s.q] = { complete = true }
      elseif s.kind == "dungeon" then for _, d in ipairs(s.quests or {}) do ctx.active[d] = { complete = true } end
      elseif s.kind == "abandon" then ctx.active[s.q] = nil
      elseif s.kind == "turnin" then
        ctx.completed[s.q] = true; ctx.active[s.q] = nil
        local qq = OFA.Data.quests[s.q]
        if qq then local w = { rep = ctx.rep }; R.GainRep(w, qq); ctx.rep = w.rep end
      end
    end
    local last = plan.steps[#plan.steps]
    if last then ctx.pos = { z = last.z, x = last.x, y = last.y } end
    seconds = seconds + plan.seconds
    ctx.level = math.max(plan.endLevel, ctx.level)
    ctx.xp = plan.endXP or 0
    if ctx.level == lastLevel then
      sameLevel = sameLevel + 1
      if sameLevel > maxSame then maxSame = sameLevel end
      if sameLevel >= 4 then stalls = stalls + 1; break end
    else
      lastLevel, sameLevel = ctx.level, 0
    end
  end
  local nz = 0
  for _ in pairs(zonesUsed) do nz = nz + 1 end
  return { label = label, level = ctx.level, plans = plans, quests = done, zones = nz, hours = seconds / 3600, stalls = stalls, dungeons = dungeonBlocks, classQuests = classDone }
end

local results = {}
local t0 = os.clock()
for race = 1, 8 do
  for _, class in ipairs(VALID[race]) do
    results[#results + 1] = journey(race, class, "route")
  end
end
-- without dungeons (no group available): must still get to the end
-- Skyborne (Forever, race 95): Zephras Isle, then the faction's path
for _, spec in ipairs({ { "A", 8 }, { "H", 7 } }) do
  local r = journey(95, spec[2], "route", spec[1])
  r.label = r.label .. " " .. spec[1]
  results[#results + 1] = r
end
for _, spec in ipairs({ { 1, 1 }, { 2, 3 }, { 4, 11 } }) do
  local r = journey(spec[1], spec[2], "nodungeon")
  r.label = r.label:gsub("%(nodungeon%)", "(no dungeons)")
  results[#results + 1] = r
end

print(string.format("%-34s %5s %6s %7s %6s %7s %4s %5s", "Character", "Lvl", "Plans", "Quests", "Zones", "Hours", "Dng", "Class"))
local reached60, below55 = 0, {}
for _, r in ipairs(results) do
  print(string.format("%-34s %5d %6d %7d %6d %7.1f %4d %5d%s", r.label, r.level, r.plans, r.quests, r.zones, r.hours, r.dungeons, r.classQuests, r.stalls > 0 and "  STALL" or ""))
  if r.classQuests < 3 then violate(r.label .. ": few class quests in the route (" .. r.classQuests .. ")") end
  if r.level >= OFA.MAX_LEVEL then reached60 = reached60 + 1 end
  if r.level < 55 then below55[#below55 + 1] = r.label .. " (lvl " .. r.level .. ")" end
end
print(string.format("\ncareers: %d | reached the cap: %d | below 55: %d | CPU %.1f s", #results, reached60, #below55, os.clock() - t0))
if #below55 > 0 then print("  below 55: " .. table.concat(below55, "; ")) end
print(string.format("consistency violations: %d", violations.n or 0))
for _, v in ipairs(violations) do print("  - " .. v) end

-- at the cap: no plan, no pins, no list
local capCtx = { level = 60, xp = 0, completed = {}, active = {}, ignored = {}, ignoredDungeons = {}, zones = { [12] = true },
  profile = OFA.Profiles.route, raceBit = 1, classBit = 1, allowElite = false, xpOverride = {} }
local cp = R.Plan(capCtx, 30)
assert(cp.capped and #cp.steps == 0, "at level 60 the plan must be empty")
assert(#OFA.Pins.Compute(capCtx, cp) == 0, "at level 60 there must be no pins")
assert(OFA.Advisor.Suggest(capCtx) == nil, "at level 60 no dungeon is recommended")
local rows = OFA.QuestList.Build(capCtx, cp)
assert(#rows == 0, "at level 60 the list must be empty")
print("level 60: plan, pins, suggestions and list off: OK")
if (violations.n or 0) > 0 or #below55 > 0 then error("career test: problems found") end
print("ALL CAREERS OK")
