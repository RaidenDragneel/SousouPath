local ADDON, OFA = ...
local R = OFA.Router
local A = {}
OFA.Advisor = A

-- a dungeon whose entrance is inside the other faction's capital (Ragefire Chasm for the Alliance, the Stockade or
-- the Hall of Thanes for the Horde, Ruins of Lordaeron for the Alliance) is not for you
function A.OpenTo(d, faction)
  local Z = d and d.entrance and OFA.Zones[d.entrance.z]
  if not (Z and Z.hub) or not faction or Z.faction == "B" then return true end
  return Z.faction == faction
end

-- Recommends ONE dungeon suited to the level, based on linked quests (pre-chains included).
-- ctx as for Router.Plan. Returns nil if no dungeon is recommendable.
function A.Suggest(ctx)
  R.Prepare()
  if ctx.level >= (OFA.MAX_LEVEL or 60) then return nil end
  local sim = { lvl = ctx.level, completed = ctx.completed, active = ctx.active }
  local best
  for _, d in ipairs(OFA.Dungeons or {}) do
    local lvl = ctx.level
    if not ctx.ignoredDungeons[d.id] and A.OpenTo(d, ctx.faction) and lvl >= d.rec[1] - 2 and lvl <= d.rec[2] + 3 then
      local act, avail = {}, {}
      for _, id in ipairs(d.quests) do
        local q = OFA.Data.quests[id]
        if q then
          if sim.active[id] then
            act[#act + 1] = id
          elseif R.eligible(q, ctx, sim, { ignoreZone = true, ignoreDungeon = true, maxOver = 3 }) then
            avail[#avail + 1] = id
          end
        end
      end
      local n = #act + #avail
      if n >= (ctx.profile.dungeonMinQuests or 2) then
        local mid = (d.rec[1] + d.rec[2]) / 2
        local fit = 1 - math.min(math.abs(lvl - mid) / 10, 1)
        local score = #act * 3 + #avail + fit * 2
        if not best or score > best.score then
          best = { dungeon = d, active = act, avail = avail, n = n, score = score }
        end
      end
    end
  end
  return best
end

-- Summary of ALL dungeons (for the window): linked quests, in log, and whether in level range.
function A.All(ctx)
  R.Prepare()
  if ctx.level >= (OFA.MAX_LEVEL or 60) then return {} end
  local sim = { lvl = ctx.level, completed = ctx.completed, active = ctx.active }
  local out = {}
  for _, d in ipairs(OFA.Dungeons or {}) do
    if A.OpenTo(d, ctx.faction) then
    local act, avail = {}, {}
    for _, id in ipairs(d.quests) do
      local q = OFA.Data.quests[id]
      if q then
        if sim.active[id] then
          act[#act + 1] = id
        elseif R.eligible(q, ctx, sim, { ignoreZone = true, ignoreDungeon = true, maxOver = 3 }) then
          avail[#avail + 1] = id
        end
      end
    end
    local lvl = ctx.level
    out[#out + 1] = {
      dungeon = d, active = act, avail = avail,
      inRange = lvl >= d.rec[1] - 2 and lvl <= d.rec[2] + 3,
      ignored = ctx.ignoredDungeons[d.id] and true or false,
    }
    end
  end
  return out
end
