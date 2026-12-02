local ADDON, OFA = ...
local R, QL = OFA.Router, OFA.QuestList
local G = { snap = nil, dismissed = {} }
OFA.Guide = G

local SAME_PLACE_YD = 300
local MAX_DONE = 2          -- ticks kept in the box: only the last ones, as feedback (the rest just clutters)
G.doneSeq = 0
local NEAR_OBJ_YD, NEAR_TURNIN_YD, MAX_NEAR = 200, 150, 3

---------------------------------------------------------------- state of a stop's items
-- an item is done if: picked up (pickup), quest complete (objective), turned in (turnin), dungeon quests finished
function G.ItemDone(it, ctx)
  local id = it.q
  if it.kind == "pickup" then return (ctx.active[id] or ctx.completed[id]) and true or false end
  if it.kind == "objective" then
    local a = ctx.active[id]
    return ctx.completed[id] or (a and a.complete) or false
  end
  if it.kind == "turnin" then return ctx.completed[id] and true or false end
  if it.kind == "bind" or it.kind == "hearth" or it.kind == "flight" or it.kind == "train" or it.kind == "vendor" or it.kind == "grind" then return it.done and true or false end
  if it.kind == "abandon" then return not ctx.active[id] end
  if it.kind == "dungeon" then
    for _, qid in ipairs(it.quests or {}) do
      local a = ctx.active[qid]
      if not (ctx.completed[qid] or (a and a.complete)) then return false end
    end
    return true
  end
  return false
end

local function key(it) return it.kind .. ":" .. tostring(it.q or it.inst or it.rec or it.t) end

local function samePlace(a, b)
  return a and b and a.z == b.z and R.dist(a, b) <= SAME_PLACE_YD
end

local function copyStop(st)
  local c = { z = st.z, x = st.x, y = st.y, title = st.title, b = st.b, items = {}, keys = {} }
  for _, it in ipairs(st.items) do
    c.items[#c.items + 1] = it
    c.keys[key(it)] = true
  end
  return c
end

-- Updates the current stop after a recompute. The stop stays while it has unfinished items: so the
-- ticks remain visible (like in a guide); new items at the same place are appended.
function G.Update(ctx, plan)
  G.stops = (plan and not plan.capped) and QL.Stops(ctx, plan) or {}
  local first = G.stops[1]
  local snap = G.snap
  local pending = false
  if snap then
    -- keep the ticks of what is done, but an unfinished item stays only if the new route still has it
    -- (otherwise a step from an outdated route could stay in the box forever)
    local inPlan = {}
    for _, s in ipairs((plan and plan.steps) or {}) do inPlan[key(s)] = true end
    local kept = {}
    for _, it in ipairs(snap.items) do
      local done = G.ItemDone(it, ctx)
      if done and not it.doneAt then G.doneSeq = G.doneSeq + 1; it.doneAt = G.doneSeq end
      if done or inPlan[key(it)] then
        kept[#kept + 1] = it
        if not done then pending = true end
      else
        snap.keys[key(it)] = nil
      end
    end
    -- only the most recent ticks stay; older done items leave the box (their key stays, so they never come back)
    local doneList = {}
    for _, it in ipairs(kept) do if it.doneAt then doneList[#doneList + 1] = it end end
    if #doneList > MAX_DONE then
      table.sort(doneList, function(a, b) return a.doneAt > b.doneAt end)
      local keep = {}
      for i = 1, MAX_DONE do keep[doneList[i]] = true end
      local trimmed = {}
      for _, it in ipairs(kept) do
        if not it.doneAt or keep[it] then trimmed[#trimmed + 1] = it end
      end
      kept = trimmed
    end
    snap.items = kept
  end
  if snap and pending then
    if first and samePlace(first, snap) then
      for _, it in ipairs(first.items) do
        if not snap.keys[key(it)] then
          snap.items[#snap.items + 1] = it
          snap.keys[key(it)] = true
        end
      end
    end
  elseif first then
    if snap and samePlace(first, snap) then
      -- same place: keep the ticks just earned and append the new steps
      for _, it in ipairs(first.items) do
        if not snap.keys[key(it)] then
          snap.items[#snap.items + 1] = it
          snap.keys[key(it)] = true
        end
      end
    else
      G.snap = copyStop(first)
      G.dismissed = {}
    end
  else
    G.snap = nil
  end
end

-- the stops: the one you are on, then the next ones of the route (excluding those at the same place)
function G.List()
  local list = {}
  if G.snap then list[1] = G.snap end
  for i, st in ipairs(G.stops or {}) do
    if not (i == 1 and samePlace(st, G.snap)) then list[#list + 1] = st end
  end
  return list
end

-- the stop shown in the box: always the one you are on
function G.Shown()
  local list = G.List()
  return list[1], 1, #list
end

-- the next stop ("Next: ...")
function G.Next()
  return G.List()[2]
end

---------------------------------------------------------------- "while you're here" and turn-ins elsewhere
local function inSnap(qid)
  if not G.snap then return false end
  for _, it in ipairs(G.snap.items) do
    if it.q == qid then return true end
    for _, d in ipairs(it.quests or {}) do if d == qid then return true end end
  end
  return false
end

-- Objectives of other log quests near you and nearby turn-ins (with distance). Light: max 40 quests x 6 spots.
function G.Nearby(ctx, pos)
  local out = {}
  if not pos then return out end
  for id, a in pairs(ctx.active) do
    local q = OFA.Data.quests[id]
    if q and not inSnap(id) and not G.dismissed[id] and not ctx.ignored[id] then
      if a.complete then
        if q.F and q.F.z == pos.z then
          local d = R.dist(pos, q.F)
          if d <= NEAR_TURNIN_YD then
            out[#out + 1] = { kind = "turnin", q = q, dist = d, pt = q.F, text = q.name, who = q.f and q.f.n }
          end
        end
      elseif q.oz == pos.z then
        for i, o in ipairs(q.o or {}) do
          local done = a.objectives and a.objectives[i] and a.objectives[i].done
          if not done then
            local best, bp
            for _, p in ipairs(o.p or (o.c and { o.c }) or {}) do
              local pt = { z = q.oz, x = p[1], y = p[2] }
              local d = R.dist(pos, pt)
              if not best or d < best then best, bp = d, pt end
            end
            if best and best <= NEAR_OBJ_YD then
              local ob = a.objectives and a.objectives[i]
              out[#out + 1] = { kind = o.t, q = q, dist = best, pt = bp, text = o.name or "?",
                have = ob and ob.have, need = ob and ob.need }
            end
          end
        end
      end
    end
  end
  table.sort(out, function(x, y) return x.dist < y.dist end)
  while #out > MAX_NEAR do table.remove(out) end
  return out
end


---------------------------------------------------------------- nearby services
G.SERVICE_ORDER = { "vendor", "repair", "innkeeper", "flight", "trainer", "bank", "mailbox", "auction", "stable" }
G.SERVICE_LABEL = OFA.TT({
  vendor = "Vendor", repair = "Repair", innkeeper = "Innkeeper", flight = "Flight master",
  trainer = "Class trainer", bank = "Bank", mailbox = "Mailbox", auction = "Auction house", stable = "Stable master",
})

-- The nearest service (by faction and, for trainers, by class). Cost = yards in the same zone,
-- otherwise travel time between zones converted to yards.
function G.NearestService(kind, ctx, pos)
  local list = OFA.Services and OFA.Services[kind]
  if not (list and pos) then return nil end
  local fac = ctx.faction or "A"
  local classID = ctx.classID
  local best, bc
  for _, e in ipairs(list) do
    local z, x, y, name, f, extra = e[1], e[2], e[3], e[4], e[5], e[6]
    if f == "AH" or f == fac then
      if kind ~= "trainer" or extra == classID then
        local pt = { z = z, x = x, y = y }
        local c = (z == pos.z) and R.dist(pos, pt) or (R.zoneTravel(pos.z, z) * 7 + 500)
        if not bc or c < bc then best, bc = { z = z, x = x, y = y, name = name, kind = kind, sub = extra }, c end
      end
    end
  end
  return best, bc
end

---------------------------------------------------------------- pace (XP/hour)
-- samples of XP earned this session: { t, cumulative gain }
G.xpSamples = {}
G.xpGained = 0
function G.AddXP(t, gained)
  G.xpGained = G.xpGained + gained
  local s = G.xpSamples
  s[#s + 1] = { t, G.xpGained }
  while #s > 2 and t - s[1][1] > 1800 do table.remove(s, 1) end
end

-- Your pace on the route: real seconds per second of route, measured over the last 45 minutes (at least 15).
-- XP comes in bursts (a batch of turn-ins, then a long kill quest), so XP/h measured over a few minutes swings from
-- 1 h to 4 h; the route's progress is steadier. 1 = as fast as the route expects, 2 = twice as slow.
G.routeSamples = {}
function G.NoteRoute(now, plan)
  if not (plan and plan.fromRoute and plan.routeClock) then return end
  local s = G.routeSamples
  if plan.routeRef ~= G.routeRef then G.routeRef = plan.routeRef; s = {}; G.routeSamples = s end   -- a new route
  -- the route's time for the step you are on (the plan's times count from the last step done)
  local cur = plan.steps and plan.steps[1]
  G.curStep = cur and cur.t or 0
  if s[#s] and s[#s][2] == plan.routeClock then return end
  s[#s + 1] = { now, plan.routeClock }
  while #s > 2 and now - s[2][1] > 2700 do table.remove(s, 1) end
end
function G.RouteFactor(now)
  local s = G.routeSamples
  if #s < 1 then return nil end
  local span = now - s[1][1]
  if span < 900 then return nil end
  -- route seconds done: the steps finished, plus the step you are on counted at the route's speed until it takes
  -- longer than the route expects (a long kill quest does not look like no progress at all)
  local last = s[#s]
  local prog = (last[2] - s[1][2]) + math.min(now - last[1], G.curStep or 0)
  if prog < 60 then return nil end
  return math.max(0.5, math.min(3, span / prog))
end

-- Time to reach a level, ONE rule for the box and the window: the route's own time (as the wizard), adjusted by
-- your pace on the route once measured. Without a route: from your XP/h. Returns seconds, XP/h, estimated (true =
-- the route's time as is, your pace not measured yet).
function G.TimeToLevel(plan, ctx, target, now)
  if not (ctx and ctx.xpMax and ctx.xp and target and target > ctx.level) then return nil end
  now = now or (GetTime and GetTime()) or 0
  local need = ctx.xpMax - ctx.xp
  local toNext = OFA.XP and OFA.XP.toNext or {}
  for l = ctx.level + 1, target - 1 do need = need + (toNext[l] or 0) end
  -- the route's time for the XP you really need (its XP still to come, mobs included); if the route runs out of
  -- XP before, the level it expects (levelAt)
  local routeSecs
  for _, c in ipairs((plan and plan.xpCurve) or {}) do
    if c[2] >= need then routeSecs = c[1]; break end
  end
  routeSecs = routeSecs or (plan and plan.levelAt and plan.levelAt[target])
  if not routeSecs and plan and target == ctx.level + 1 and OFA.Router.TimeToXP then routeSecs = OFA.Router.TimeToXP(plan, need) end
  if routeSecs and routeSecs > 0 then
    -- your pace: this session's once measured, else the one learned in the past sessions
    local f = plan.fromRoute and (G.RouteFactor(now) or (OFA.Learn and OFA.Learn.Pace()))
    local secs = routeSecs * (f or 1)
    return secs, need / secs * 3600, not f
  end
  local rate = G.XPRate(now)
  if rate and rate > 0 then return need / rate * 3600, rate, false end
  return nil
end

-- XP/hour measured over the last 30 minutes (needs at least 3 minutes of play with XP), otherwise nil
function G.XPRate(now)
  local s = G.xpSamples
  if #s < 2 then return nil end
  local t0, x0 = s[1][1], s[1][2]
  local span = now - t0
  if span < 180 then return nil end
  return (G.xpGained - x0) / span * 3600
end
