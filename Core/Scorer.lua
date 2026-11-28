local ADDON, OFA = ...
local S = {}
OFA.Scorer = S

-- quest XP reduction by level difference (Classic estimate)
function S.levelMod(plvl, qlvl)
  local d = plvl - qlvl
  if d <= 5 then return 1 end
  if d == 6 then return 0.8 end
  if d == 7 then return 0.6 end
  if d == 8 then return 0.4 end
  if d == 9 then return 0.2 end
  return 0.1
end

-- Quest XP: real reward from the log if you are doing it, otherwise real XP from the DB (Forever traces),
-- otherwise an estimate by level. The level-difference reduction applies (to estimates/DB only).
function S.xp(q, plvl, ctx)
  local ov = ctx.xpOverride and ctx.xpOverride[q.id]
  if ov and ov > 0 then return ov end
  local lv = q.lvl
  if not lv or lv < 1 then lv = plvl end
  local base = q.xp
  if not base then
    local t = OFA.XP.quest
    base = t[math.min(lv, #t)]
  end
  return base * S.levelMod(plvl, lv)
end

-- estimated work time (seconds) for a quest's objectives
function S.workSeconds(q)
  local n = 0
  for _, o in ipairs(q.o or {}) do
    if o.t == "kill" then n = n + 1.3
    elseif o.t == "item" then n = n + 1.6
    elseif o.t == "obj" then n = n + 0.8
    else n = n + 0.5 end
  end
  if n == 0 then return 0 end
  return 60 + 100 * n
end

function S.dungeonSeconds(instId)
  local d = OFA.DungeonById and OFA.DungeonById[instId]
  return ((d and d.minutes) or 30) * 60
end
