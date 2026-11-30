local ADDON, OFA = ...
local Tr = OFA.T
local R = OFA.Router
local S = OFA.Scorer
local P = {}
OFA.Pins = P

P.MAX_OVER = 4          -- don't show quests above player level + 4 (red/skull)
P.DEFAULT_GREEN = 6     -- fallback if GetQuestGreenRange doesn't exist: below level-6 = grey

local function qlevel(q, lvl)
  local l = q.lvl
  if not l or l < 1 then return lvl end
  return l
end

-- quest level: for log quests use the REAL level read from the game (Forever may have changed it)
function P.Level(q, ctx)
  local act = ctx.active and ctx.active[q.id]
  if act and act.level and act.level > 0 then return act.level end
  return qlevel(q, ctx.level)
end

-- level tag: [18] normal, [18D] dungeon, [18+] elite (ql = level to show, if known from the game)
function P.Tag(q, lvl, ql)
  ql = ql or qlevel(q, lvl)
  if q.inst then return "[" .. ql .. "D]" end
  if q.elite then return "[" .. ql .. "+]" end
  return "[" .. ql .. "]"
end

-- difficulty color: same colors and thresholds as Blizzard's GetQuestDifficultyColor
-- (red >= +5, orange >= +3, yellow -2 to +2, green, grey below the green range)
function P.DiffColor(ql, lvl, green)
  if GetQuestDifficultyColor then
    local ok, c = pcall(GetQuestDifficultyColor, ql)
    if ok and type(c) == "table" and c.r then return c.r, c.g, c.b end
  end
  local d = ql - lvl
  if d >= 5 then return 1.0, 0.1, 0.1 end
  if d >= 3 then return 1.0, 0.5, 0.25 end
  if d >= -2 then return 1.0, 1.0, 0.0 end
  if -d <= (green or P.DEFAULT_GREEN) then return 0.25, 0.75, 0.25 end
  return 0.5, 0.5, 0.5
end

local function round1(v) return math.floor(v * 10 + 0.5) end

-- Groups the spots of an objective into areas (spots closer than AREA_JOIN map-% join the same area).
-- Returns { {x, y, r}, ... }: center and radius in map %.
local AREA_JOIN = 9
function P.Areas(pts)
  local areas = {}
  for _, p in ipairs(pts) do
    local best, bd
    for _, a in ipairs(areas) do
      local d = math.sqrt((a.sx / a.n - p[1]) ^ 2 + (a.sy / a.n - p[2]) ^ 2)
      if d <= AREA_JOIN and (not bd or d < bd) then best, bd = a, d end
    end
    if not best then best = { sx = 0, sy = 0, n = 0, pts = {} }; areas[#areas + 1] = best end
    best.sx, best.sy, best.n = best.sx + p[1], best.sy + p[2], best.n + 1
    best.pts[#best.pts + 1] = p
  end
  local out = {}
  for _, a in ipairs(areas) do
    local cx, cy, r = a.sx / a.n, a.sy / a.n, 0
    for _, p in ipairs(a.pts) do r = math.max(r, math.sqrt((p[1] - cx) ^ 2 + (p[2] - cy) ^ 2)) end
    out[#out + 1] = { x = cx, y = cy, r = r + 1.5, pts = a.pts }
  end
  return out
end

-- Computes the pins to show on the maps.
-- Available: only quests you can pick up NOW (min level, prerequisites, class/race), not grey, not too high.
-- In the log: turn-in (?) if complete, objective spots otherwise.
function P.Compute(ctx, plan)
  R.Prepare()
  if ctx.level >= (OFA.MAX_LEVEL or 60) then return {} end
  local lvl = ctx.level
  local green = ctx.greenRange or P.DEFAULT_GREEN
  local low = lvl - green
  local sim = { lvl = lvl, completed = ctx.completed, active = ctx.active }
  local planned = {}
  if plan then
    for _, s in ipairs(plan.steps) do
      if s.kind == "pickup" and s.q then planned[s.q] = true end
    end
  end

  local groups, order = {}, {}
  local function add(grp, z, x, y, npc, entry)
    local key = grp .. ":" .. z .. ":" .. round1(x) .. ":" .. round1(y)
    local pin = groups[key]
    if not pin then
      pin = { z = z, x = x, y = y, npc = npc, grp = grp, entries = {} }
      groups[key] = pin
      order[#order + 1] = pin
    end
    if npc and not pin.npc then pin.npc = npc end
    pin.entries[#pin.entries + 1] = entry
  end

  for _, q in ipairs(R.all) do
    if not ctx.ignored[q.id] then
      local a = ctx.active[q.id]
      if a then
        if a.complete then
          if q.F then add("giver", q.F.z, q.F.x, q.F.y, q.f and q.f.n, { kind = "turnin", q = q }) end
        else
          if q.inst then
            local d = OFA.DungeonById[q.inst]
            if d then
              add("obj", d.entrance.z, d.entrance.x, d.entrance.y, nil,
                { kind = "objective", q = q, what = Tr("Entrance: ") .. d.name })
            end
          else
            -- one pin per objective area (spots grouped), with the area radius; finished objectives are left out
            local live = a.objectives
            for i, o in ipairs(q.o or {}) do
              local lo = live and live[i]
              if not (lo and lo.done) and q.oz then
                local pts = o.p or (o.c and { o.c }) or {}
                for _, cl in ipairs(P.Areas(pts)) do
                  add("obj", q.oz, cl.x, cl.y, nil, { kind = "objective", q = q, what = o.name, t = o.t, r = cl.r,
                    spots = cl.pts, have = lo and lo.have, need = lo and lo.need })
                end
              end
            end
          end
          if q.F then add("giver", q.F.z, q.F.x, q.F.y, q.f and q.f.n, { kind = "ready", q = q }) end
        end
      elseif q.P and qlevel(q, lvl) >= low
        and R.eligible(q, ctx, sim, { ignoreZone = true, ignoreDungeon = true, ignoreElite = true, maxOver = P.MAX_OVER }) then
        add("giver", q.P.z, q.P.x, q.P.y, q.s and q.s.n, { kind = "avail", q = q, planned = planned[q.id] })
      end
    end
  end

  -- pin icon: yellow ? (turn-in) > ! (available) > grey ? (in progress) > objective dot
  for _, pin in ipairs(order) do
    local has = {}
    local dungeonOnly = true
    for _, e in ipairs(pin.entries) do
      has[e.kind] = true
      if not e.q.inst then dungeonOnly = false end
    end
    for _, e in ipairs(pin.entries) do
      if e.kind == "objective" then
        pin.r = math.max(pin.r or 0, e.r or 0)
        pin.t = pin.t or e.t
        if e.spots then
          pin.spots = pin.spots or {}
          for _, p in ipairs(e.spots) do pin.spots[#pin.spots + 1] = p end
        end
      end
    end
    if has.turnin then pin.icon = "turnin"
    elseif has.avail then pin.icon = dungeonOnly and "dungeon" or "avail"
    elseif has.ready then pin.icon = "ready"
    else pin.icon = "objective" end
    table.sort(pin.entries, function(a, b)
      local rank = { turnin = 1, avail = 2, ready = 3, objective = 4 }
      if rank[a.kind] ~= rank[b.kind] then return rank[a.kind] < rank[b.kind] end
      return a.q.id < b.q.id
    end)
  end
  return order
end

-- estimated XP shown in the tooltip (rounded to 10)
function P.XPText(q, ctx)
  local xp = S.xp(q, ctx.level, ctx)
  local real = ctx.xpOverride and ctx.xpOverride[q.id]
  return string.format("(%s%dxp)", real and "" or "~", math.floor(xp / 10 + 0.5) * 10)
end
