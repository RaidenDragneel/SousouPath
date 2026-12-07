local ADDON, OFA = ...
local Tr = OFA.T
-- The ROUTE: built once when you choose your zones (the wizard spinner, or in the background), saved per character,
-- then followed like a written guide. A step ticks when the game confirms it (also if you do it out of order); the
-- route is NOT rebuilt after every quest. It is rebuilt only when:
--   * the settings that shape it change (zones, dungeons, elite, auto zones, skipped quests);
--   * the step you are on cannot be done (quest not offered to you, e.g. level too low);
--   * your level is far from the one the route expected at this point (you leveled faster or slower);
--   * the route is finished before the level cap;
--   * you ask for it (Recalculate button, /sp replan).
-- Quests unlocked by reputation and dungeon chains are already in the route: the simulation earns the reputation
-- and opens the chains at the right moment.
local Rt = {}
OFA.Route = Rt

local VIEW = 60            -- steps handed to the box and the pins (the next ones not done yet); the window shows all
local DRIFT = 3            -- levels of difference from the route's expectation that trigger a rebuild

local KIND = { "pickup", "objective", "turnin", "dungeon" }
local KIND_OF = {}
for i, k in ipairs(KIND) do KIND_OF[k] = i end

---------------------------------------------------------------- settings fingerprint
-- what shapes the route: if it changes, the saved route no longer matches your choices
function Rt.Signature(DB)
  DB = DB or SousouPathDB
  local z = {}
  for a, on in pairs(DB.zones or {}) do if on then z[#z + 1] = a end end
  table.sort(z)
  local ign = {}
  for k in pairs(DB.ignored or {}) do ign[#ign + 1] = tostring(k) end
  for k in pairs(DB.ignoredDungeons or {}) do ign[#ign + 1] = "d" .. tostring(k) end
  for k in pairs(OFA.sessionSkip or {}) do ign[#ign + 1] = "s" .. tostring(k) end
  table.sort(ign)
  return table.concat(z, ",") .. "|" .. tostring(DB.dungeons ~= false) .. tostring(DB.allowElite and true or false) ..
    tostring(DB.autoZones ~= false) .. "|" .. table.concat(ign, ",")
end

-- route format / data version: a saved route of an older one is built again (2: Stormwind, Redridge, Mulgore and
-- Eastern Plaguelands coordinates corrected in 1.0.12)
Rt.VERSION = 2
function Rt.Get()
  local r = SousouPathCharDB and SousouPathCharDB.route
  if type(r) == "table" and type(r.steps) == "table" and r.v == Rt.VERSION then return r end
  return nil
end

-- stores a finished simulation as the route (and drops any build still running: it was for older choices)
function Rt.Store(st, sig)
  if not (SousouPathCharDB and st and st.steps) then return end
  if Rt.building and Rt.building.sim ~= st then Rt.building = nil end
  -- zones added for you (automatic widening) that the route really goes to
  local added, used = {}, {}
  for _, r in ipairs(st.steps) do if r[3] then used[r[3]] = true end end
  for z in pairs(st.ctx.zones or {}) do
    if used[z] and not (st.chosen and st.chosen[z]) then added[#added + 1] = z end
  end
  table.sort(added)
  SousouPathCharDB.route = {
    v = Rt.VERSION, sig = sig or Rt.Signature(), steps = st.steps, level = st.startLevel, toLevel = st.ctx.level,
    hours = OFA.Sim.TimeTo(st.steps, OFA.MAX_LEVEL or 60) / 3600, added = added, known = st.known0,
  }
  OFA.flightsNew = nil
end

function Rt.Clear() if SousouPathCharDB then SousouPathCharDB.route = nil end end

---------------------------------------------------------------- reading the route
local function objectiveSummary(q)
  local names = {}
  for _, o in ipairs(q.o or {}) do
    if o.name and #names < 2 then names[#names + 1] = o.name end
  end
  return table.concat(names, ", ")
end

-- full step (as the planner makes them) from a compact record; nil if the quest is gone from the data
local function expand(r)
  local kind = r[1]
  local s = { kind = kind, q = r[2], z = r[3], x = r[4], y = r[5], lvl = r[6], b = r[7], t = r[8], xp = r[9] }
  if kind == "bind" or kind == "hearth" then
    s.inn = OFA.Names and OFA.Names.Npc(r[10]) or r[10]
    s.name = kind == "bind" and Tr("Set your Hearthstone") or Tr("Use your Hearthstone")
    s.who = kind == "bind" and s.inn or nil
    return s
  end
  if kind == "flight" then
    s.who, s.name = OFA.Names and OFA.Names.Npc(r[10]) or r[10], Tr("Unlock the flight point")
    return s
  end
  if kind == "grind" then
    -- kill mobs here until a level (r[11]; nil: for a while, the route goes on after)
    s.who = OFA.Names and OFA.Names.Npc(r[10]) or r[10]
    s.toLevel = r[11]
    s.name = r[11] and string.format(Tr("Grind to level %d"), r[11]) or Tr("Grind for a while")
    return s
  end
  if kind == "train" or kind == "vendor" then
    s.who = OFA.Names and OFA.Names.Npc(r[10]) or r[10]
    s.name = kind == "train" and Tr("Train your new spells") or Tr("Sell, repair and restock")
    return s
  end
  if kind == "dungeon" then
    local d = OFA.DungeonById and OFA.DungeonById[r[10]]
    s.inst, s.quests, s.name = r[10], r[11] or {}, d and d.name or r[10]
    return s
  end
  local q = OFA.Data.quests[s.q or 0]
  if not q then return nil end
  s.name, s.qlvl = q.name, q.lvl
  if kind == "pickup" then s.who, s.turn = q.s and q.s.n, q.f and q.f.n
  elseif kind == "turnin" then s.who = q.f and q.f.n
  elseif kind == "abandon" then -- nothing else: you drop it from the log
  else s.what, s.turn, s.noCoords = objectiveSummary(q), q.f and q.f.n, (q.O == nil) or nil end
  return s
end

local TRAVEL = { bind = true, hearth = true, flight = true, train = true, vendor = true, grind = true }
Rt.TRAVEL = TRAVEL

local function recordDone(r, ctx)
  local kind, id = r[1], r[2]
  if TRAVEL[kind] then return false end
  if kind == "pickup" then return (ctx.active[id] or ctx.completed[id]) and true or false end
  if kind == "objective" then
    local a = ctx.active[id]
    return ctx.completed[id] or (a and a.complete) or false
  end
  if kind == "turnin" then return ctx.completed[id] and true or false end
  if kind == "abandon" then return not ctx.active[id] end
  for _, qid in ipairs(r[11] or {}) do
    local a = ctx.active[qid]
    if not (ctx.completed[qid] or (a and a.complete)) then return false end
  end
  return true
end

-- The part of the route still to do, shaped like a planner result: { steps, seconds, xp, endLevel, events, capped }.
-- events: { t, xp } of the turn-ins, t counted from now (for the time to the next level).
function Rt.View(ctx, route, limit)
  limit = limit or VIEW
  route = route or Rt.Get()
  if not route then return nil end
  local plan = { steps = {}, seconds = 0, xp = 0, events = {}, endLevel = ctx.level, fromRoute = true }
  if ctx.level >= (OFA.MAX_LEVEL or 60) then plan.capped = true; return plan end
  local tBase, first, lastT
  local prevT = 0
  local pendingPick, pendingObj = {}, {}
  -- bind / hearth: done once you did it (route.travelDone) or once the next quest step after it is done
  local travelDone, nextDone = route.travelDone or {}, false
  local flights = (SousouPathCharDB and SousouPathCharDB.flights) or {}
  local passed = {}
  for i = #route.steps, 1, -1 do
    local r = route.steps[i]
    if TRAVEL[r[1]] then passed[i] = travelDone[i] or nextDone or (r[1] == "flight" and flights[r[3]])
      or (r[1] == "grind" and r[11] and ctx.level >= r[11]) or false
    else nextDone = recordDone(r, ctx) end
  end
  local function passedOrDone(i)
    local r = route.steps[i]
    return passed[i] or (not TRAVEL[r[1]] and (recordDone(r, ctx) or (r[2] and ctx.ignored[r[2]]))) or false
  end
  for i, r in ipairs(route.steps) do
    if passedOrDone(i) then
      prevT = r[8] or prevT
    else
      local list = { r }
      -- the route expected this quest in another state (e.g. items lost, quest abandoned): before its turn-in,
      -- show what is really missing (pick it up again, or its objectives)
      local q = r[2] and OFA.Data.quests[r[2]]
      if r[1] == "pickup" then pendingPick[r[2]] = true
      elseif r[1] == "objective" then pendingObj[r[2]] = true
      elseif r[1] == "turnin" and q then
        local a = ctx.active[r[2]]
        if not a and not pendingPick[r[2]] and q.P then
          list = { { "pickup", r[2], q.P.z, q.P.x, q.P.y, r[6], r[7], r[8] }, { "objective", r[2], (q.O or q.P).z,
            (q.O or q.P).x, (q.O or q.P).y, r[6], r[7], r[8] }, r }
          if (q.work or 0) == 0 then table.remove(list, 2) end
        elseif a and not a.complete and not pendingObj[r[2]] and (q.work or 0) > 0 then
          local o = q.O or q.P or q.F
          list = { { "objective", r[2], o.z, o.x, o.y, r[6], r[7], r[8] }, r }
        end
      end
      for _, rr in ipairs(list) do
      local s = expand(rr)
      if s then
        s.rec = i
        if not first then first = i; tBase = prevT end
        if #plan.steps < limit then
          plan.steps[#plan.steps + 1] = s
          s.t = (s.t or tBase) - tBase
          if s.kind == "turnin" and s.xp then
            plan.xp = plan.xp + s.xp
            plan.events[#plan.events + 1] = { t = s.t, xp = s.xp }
          end
          lastT = s.t
          plan.endLevel = math.max(plan.endLevel, s.lvl or 0)
        end
      end
      end
    end
  end
  plan.seconds = lastT or 0
  plan.first = first
  -- when the route reaches each level (seconds from now), over the WHOLE route, not just the steps shown: the box
  -- shows the same time as the wizard and the window (the route's own level model: quests + the mobs on the way)
  plan.levelAt = {}
  if tBase then
    for i = first or 1, #route.steps do
      local r = route.steps[i]
      local L = r[6]
      if L and L > ctx.level and not plan.levelAt[L] and not passedOrDone(i) then
        -- a record carries the level at its start: the level was reached at the step before (the turn-in)
        local prev = route.steps[i - 1]
        local at = (prev and prev[8]) or r[8] or 0
        for l = ctx.level + 1, L do plan.levelAt[l] = plan.levelAt[l] or math.max(0, at - tBase) end
      end
    end
  end
  -- the XP still to come on the whole route ({ t, cumulative XP }, mobs on the way included): the time to a level
  -- is read from the XP you really still need, not from the level the route expected you to have by now
  plan.xpCurve = {}
  if tBase then
    local got, mob = 0, 1 + (OFA.Router.MOB_XP_FACTOR or 0)
    for i = first or 1, #route.steps do
      local r = route.steps[i]
      if r[1] == "turnin" and not passedOrDone(i) then
        local xp = (ctx.xpOverride and ctx.xpOverride[r[2]]) or r[9]
        if xp and xp > 0 then
          got = got + xp * mob
          plan.xpCurve[#plan.xpCurve + 1] = { (r[8] or 0) - tBase, got }
        end
      end
    end
  end
  local lastRec = route.steps[#route.steps]
  plan.routeLeft = math.max(0, ((lastRec and lastRec[8]) or 0) - (tBase or 0))   -- seconds to the end of the route
  plan.routeTo = route.toLevel
  plan.routeClock, plan.routeRef = tBase, route   -- where you are on the route's clock (for your pace, Guide)
  plan.added = route.added
  return plan
end

-- flight points just read at a flight master that the route did not count on (it guessed them as unknown, and they
-- are not in a zone it already went through): worth a recalculation. Returns their zone names.
function Rt.NewFlights(ctx, zones)
  local route = Rt.Get()
  if not (route and route.known) then return {} end
  local passed = {}
  for _, r in ipairs(route.steps) do
    if not recordDone(r, ctx) then break end
    passed[r[3]] = true
  end
  -- the route unlocks these itself ("Unlock the flight point" steps) and counts on them from there
  for _, r in ipairs(route.steps) do if r[1] == "flight" then passed[r[3]] = true end end
  local out = {}
  for z in pairs(zones or {}) do
    if not route.known[z] and not passed[z] and OFA.Zones[z] then out[#out + 1] = OFA.Zones[z].name end
  end
  table.sort(out)
  return out
end

-- quests the route abandons (full log) and that are not in your log any more: not planned again
function Rt.Dropped(ctx, route)
  route = route or Rt.Get()
  local out = {}
  for _, r in ipairs((route and route.steps) or {}) do
    if r[1] == "abandon" and not ctx.active[r[2]] then out[r[2]] = true end
  end
  return out
end

-- you set / used your Hearthstone: tick the bind / hearth step that is next on the route
function Rt.MarkTravel(kind, ctx)
  local route = Rt.Get()
  if not (route and ctx) then return false end
  local v = Rt.View(ctx, route, 6)
  for _, s in ipairs((v and v.steps) or {}) do
    if s.kind == kind and s.rec then
      route.travelDone = route.travelDone or {}
      route.travelDone[s.rec] = true
      return true
    end
  end
  return false
end

---------------------------------------------------------------- when to rebuild
-- returns a reason (text) if the saved route should be rebuilt, else nil
function Rt.NeedsRebuild(ctx, route)
  route = route or Rt.Get()
  if ctx.level >= (OFA.MAX_LEVEL or 60) then return nil end
  if not route then return Tr("no route yet") end
  if route.sig ~= Rt.Signature() then return Tr("your choices changed") end
  local curRec
  for _, r in ipairs(route.steps) do
    if not (recordDone(r, ctx) or ctx.ignored[r[2]]) and (r[1] == "dungeon" or OFA.Data.quests[r[2] or 0]) then
      curRec = r; break
    end
  end
  -- the guard avoids rebuilding again and again for the same reason at the same level
  local function guarded(reason)
    local key = reason .. "@" .. ctx.level
    if Rt.rebuiltAt == key then return nil end
    return reason, key
  end
  if not curRec then return guarded(Tr("route finished before level ") .. (OFA.MAX_LEVEL or 60)) end
  local exp = curRec[6] or ctx.level
  if ctx.level >= exp + DRIFT then return guarded(Tr("you are ahead of the route")) end
  if ctx.level <= exp - DRIFT then return guarded(Tr("you are behind the route")) end
  if curRec[1] == "pickup" then
    -- your log filled up with quests outside the route: the route plans again around it (abandons, order)
    if ctx.logMax and (ctx.logUsed or 0) >= ctx.logMax then return guarded(Tr("your quest log is full")) end
    local q = OFA.Data.quests[curRec[2]]
    local sim = { lvl = ctx.level, completed = ctx.completed, active = ctx.active, rep = ctx.rep }
    if q and not OFA.Router.eligible(q, ctx, sim, { ignoreZone = true, ignoreDungeon = true, maxOver = 60 }) then
      return guarded(Tr("the next quest is not offered to you"))
    end
  end
  return nil
end

---------------------------------------------------------------- building (one plan per frame)
Rt.building = nil      -- { sim = Sim state, sig, reason }

function Rt.Rebuild(reason)
  if not SousouPathDB then return end
  local ctx = OFA.BuildContext()
  if ctx.level >= (OFA.MAX_LEVEL or 60) then return end
  ctx.zones = OFA.Util.copy(SousouPathDB.zones or {})
  ctx.autoZones = SousouPathDB.autoZones ~= false
  Rt.building = { sim = OFA.Sim.New(ctx), sig = Rt.Signature(), reason = reason or "recalculating", level = ctx.level }
  Rt.Driver()
end

function Rt.Step()
  local b = Rt.building
  if not b then return true end
  if not OFA.Sim.Advance(b.sim) then return false end
  if b.sig ~= Rt.Signature() then Rt.Rebuild(Tr("your choices changed")); return false end
  Rt.Store(b.sim, b.sig)
  Rt.building = nil
  return true
end

-- finishes a build right away (tests, /sp replan now)
function Rt.Finish()
  while Rt.building and not Rt.Step() do end
end

-- how far the rebuild is (0..1), nil when none is running
function Rt.Progress()
  local b = Rt.building
  return b and OFA.Sim.Progress(b.sim) or nil
end

local driver
function Rt.Driver()
  if driver or not CreateFrame then return end
  driver = CreateFrame("Frame")
  local shown = 0
  driver:SetScript("OnUpdate", function(_, el)
    if not Rt.building then return end
    if Rt.Step() then
      if OFA.Recompute then OFA.Recompute() end
      return
    end
    -- the progress bar of the window and the percent in the box, twice a second
    shown = shown + (el or 0)
    if shown >= 0.5 then
      shown = 0
      if OFA.Window and OFA.Window.ShowProgress then pcall(OFA.Window.ShowProgress) end
      if OFA.UI and OFA.UI.Refresh then pcall(OFA.UI.Refresh) end
    end
  end)
end

-- checks the route and starts a rebuild when needed; returns true while a rebuild is running
function Rt.Check(ctx)
  if Rt.building then
    -- choices changed while building: that build is already old, start again with the new ones
    if Rt.building.sig ~= Rt.Signature() then Rt.Rebuild(Tr("your choices changed")) end
    return true
  end
  -- the wizard builds the route itself (its summary spinner): nothing to do before it is finished
  if not (SousouPathDB and SousouPathDB.wizardDone) then return false end
  local reason, key = Rt.NeedsRebuild(ctx)
  if reason then
    Rt.lastReason = reason
    if key then Rt.rebuiltAt = key end      -- the same reason at the same level will not rebuild again
    Rt.Rebuild(reason)
    return true
  end
  return false
end
