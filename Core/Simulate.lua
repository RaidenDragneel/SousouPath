local ADDON, OFA = ...
-- Route builder: follows the route from the current state to the level cap, plan after plan, as a player would
-- (picks up, completes, turns in, stays where the plan ends). It records every step: that list IS the route the
-- player follows in game (Core/Route.lua). Also gives the wizard summary.
-- It runs one plan per call to Sim.Advance, so the game never freezes (the wizard calls it once per frame).
local Sim = {}
OFA.Sim = Sim

local MAX_PLANS, STEPS_PER_PLAN = 90, 40

local function copySet(t)
  local o = {}
  for k, v in pairs(t or {}) do o[k] = (type(v) == "table") and { complete = v.complete } or v end
  return o
end

-- ctx: a context like OFA.BuildContext() (zones = the chosen ones). Returns a simulation state.
function Sim.New(ctx)
  if OFA.Learn then OFA.Learn.Apply() end      -- XP from mobs as you play (learned), or the default
  local c = {}
  for k, v in pairs(ctx) do c[k] = v end
  c.completed, c.active = copySet(ctx.completed), copySet(ctx.active)
  c.zones = copySet(ctx.zones)
  c.rep = copySet(ctx.rep)
  c.xpOverride = {}
  c.known = copySet(ctx.known)             -- flight points known: grows as the route goes through new zones
  c.dropped = copySet(ctx.dropped)         -- quests the route abandoned (full log): not taken again
  return {
    ctx = c, startLevel = ctx.level, seconds = 0, quests = 0, dungeons = 0, plans = 0,
    zoneSteps = {}, zoneLv = {}, zoneFirst = {}, order = 0, firstStops = nil, done = false, sameLevel = 0,
    steps = {}, bOff = 0, chosen = copySet(ctx.zones),
    startXP = ctx.xp or 0, logStart = ctx.logUsed or 0, known0 = copySet(ctx.known),
  }
end

local function track(st, s)
  local Z = OFA.Zones[s.z]
  if not Z or Z.hub or s.kind == "dungeon" then return end
  local z = s.z
  st.zoneSteps[z] = (st.zoneSteps[z] or 0) + 1
  st.zoneHist = st.zoneHist or {}
  local h = st.zoneHist[z] or {}
  st.zoneHist[z] = h
  h[s.lvl] = (h[s.lvl] or 0) + 1
  local lv = st.zoneLv[z]
  if not lv then
    st.order = st.order + 1
    st.zoneFirst[z] = st.order
    st.zoneLv[z] = { s.lvl, s.lvl }
  else
    if s.lvl < lv[1] then lv[1] = s.lvl end
    if s.lvl > lv[2] then lv[2] = s.lvl end
  end
end

-- second pass (Core/RouteOpt.lua): reorders the stops of the finished route to cut the back and forth
local function optimize(st)
  if not st.opt then
    if not OFA.RouteOpt or #st.steps < 4 then st.done = true; return true end
    st.opt = OFA.RouteOpt.New(st.steps, st.startLevel, st.startXP, st.logStart, st.ctx.logMax or 20,
      st.ctx.profile and st.ctx.profile.maxOver)
  end
  -- in game the build is sliced by the coroutine (Sim.Advance); outside the game: a fixed number of tries
  if not OFA.RouteOpt.Step(st.opt, st.sliced and 1e9 or 25) then return false end
  local steps, secs = OFA.RouteOpt.Steps(st.opt, st.steps)
  OFA.Util.Yield()
  st.planSeconds = st.seconds
  -- the last passes measure trips for this character (class teleports, flight points it has)
  OFA.Router.SetTraveller(st.ctx, copySet(st.ctx.known))
  -- flight points: unlock them on the first visit of each zone (the route counts on them for the trips after)
  if OFA.FlightPoints then
    steps, secs = OFA.FlightPoints.Apply(steps, { faction = st.ctx.faction, known = st.known0 })
    OFA.Util.Yield()
  end
  -- service stops: class trainer when new spells are waiting, a merchant (sell, repair, restock) about once an hour
  if OFA.Errands then
    steps, secs, st.errandSecs = OFA.Errands.Apply(steps, { faction = st.ctx.faction, classID = st.ctx.classID,
      startLevel = st.startLevel, trained = st.ctx.trainedAt })
    OFA.Util.Yield()
  end
  -- last pass: hearthstone (set it at an inn you will come back to, use it for the trip back)
  if OFA.Hearth then
    local saved
    steps, secs, saved = OFA.Hearth.Apply(steps, { faction = st.ctx.faction, readyIn = st.ctx.hearthReadyIn, bind = st.ctx.bind })
    st.hearthSaved = saved
  end
  st.steps, st.seconds = steps, secs
  st.done = true
  return true
end

-- one plan (then the optimization, in small chunks); returns true when finished
local advance
local SLICE_MS = 8
function Sim.Advance(st)
  -- in game: the whole build runs in a coroutine, about 8 ms per frame (no freeze, even for a long plan)
  if debugprofilestop and coroutine then
    if st.done then return true end
    if not st.co then
      st.co = coroutine.create(function()
        st.sliced = true
        while not advance(st) do OFA.Util.Yield() end
      end)
    end
    OFA.Util.SliceBegin(st.co, st.sliceMs or SLICE_MS)
    local ok, err = coroutine.resume(st.co)
    OFA.Util.SliceBegin(nil)
    if not ok then st.co = nil; error(err, 0) end
    if coroutine.status(st.co) == "dead" then st.done = true; return true end
    return false
  end
  return advance(st)
end

advance = function(st)
  if st.done then return true end
  if st.planned then return optimize(st) end
  local ctx = st.ctx
  local maxL = OFA.MAX_LEVEL or 60
  if ctx.level >= maxL or st.plans >= MAX_PLANS then st.planned = true; return false end
  local plan = OFA.ZonePicker.PlanAuto(ctx, STEPS_PER_PLAN, ctx.autoZones ~= false)
  for _, z in ipairs(ctx.autoAdd or {}) do ctx.zones[z] = true end
  if plan.known then ctx.known = plan.known end
  if plan.dropped then ctx.dropped = plan.dropped end
  st.plans = st.plans + 1
  if #plan.steps == 0 then st.planned = true; return false end
  if not st.firstStops then
    st.firstStops = {}
    for _, s in ipairs(OFA.QuestList.Stops(ctx, plan)) do
      if #st.firstStops < 3 then st.firstStops[#st.firstStops + 1] = s.title end
    end
  end
  local maxB = 0
  for _, s in ipairs(plan.steps) do
    -- compact record: { kind, q, z, x, y, lvl, bundle, t (seconds from the route start), xp, inst, quests }
    local r2 = function(v) return v and math.floor(v * 100 + 0.5) / 100 end
    st.steps[#st.steps + 1] = { s.kind, s.q, s.z, r2(s.x), r2(s.y), s.lvl, st.bOff + (s.b or 0),
      math.floor(st.seconds + (s.t or 0) + 0.5), s.xp and math.floor(s.xp + 0.5), s.inst, s.toLevel or s.quests }
    if (s.b or 0) > maxB then maxB = s.b end
    track(st, s)
    if s.kind == "pickup" then ctx.active[s.q] = ctx.active[s.q] or { complete = false }
    elseif s.kind == "objective" then ctx.active[s.q] = { complete = true }
    elseif s.kind == "dungeon" then
      st.dungeons = st.dungeons + 1
      for _, d in ipairs(s.quests or {}) do ctx.active[d] = { complete = true } end
    elseif s.kind == "abandon" then
      ctx.active[s.q] = nil
    elseif s.kind == "turnin" then
      ctx.completed[s.q] = true
      ctx.active[s.q] = nil
      st.quests = st.quests + 1
      local q = OFA.Data.quests[s.q]
      if q then local w = { rep = ctx.rep }; OFA.Router.GainRep(w, q); ctx.rep = w.rep end
    end
  end
  st.bOff = st.bOff + maxB
  -- quest log after this plan (the next plan starts from it; quests outside the database stay in the log)
  local n = 0
  for _ in pairs(ctx.active) do n = n + 1 end
  ctx.logUsed = n                           -- quests outside the database are in ctx.active too
  local last = plan.steps[#plan.steps]
  ctx.pos = { z = last.z, x = last.x, y = last.y }
  st.seconds = st.seconds + (plan.seconds or 0)
  local before = ctx.level
  ctx.level = math.max(plan.endLevel or ctx.level, ctx.level)
  ctx.xp = plan.endXP or 0
  ctx.xpMax = nil
  if ctx.level == before then st.sameLevel = st.sameLevel + 1 else st.sameLevel = 0 end
  if st.sameLevel >= 4 or ctx.level >= maxL then st.planned = true end
  return false
end

-- how far the build is (0..1): the plan up to the last level (by XP, so each part weighs what it takes), then the
-- optimization passes
local function xpFrom(l0, l)
  local t = 0
  for i = l0, l - 1 do t = t + ((OFA.XP and OFA.XP.toNext[i]) or 0) end
  return t
end
function Sim.Progress(st)
  if not st then return 0 end
  if st.done then return 1 end
  if not st.planned then
    local maxL = OFA.MAX_LEVEL or 60
    local all = xpFrom(st.startLevel, maxL)
    if all <= 0 then return 0 end
    local got = xpFrom(st.startLevel, st.ctx.level) + (st.ctx.xp or 0)
    return 0.75 * math.max(0, math.min(1, got / all))
  end
  local o = st.opt
  local f = 0
  if o and o.blocks and #o.blocks > 0 then
    f = math.min(1, ((o.pass or 1) - 1 + (o.i or 1) / #o.blocks) / (OFA.RouteOpt.MAX_PASSES or 3))
  end
  return 0.75 + 0.24 * f
end

-- seconds from the route start until the level is reached (the step that levels up; records carry the level at
-- their start). The end of the route if it never gets there. The box and the window use the same rule.
function Sim.TimeTo(steps, level)
  for i, r in ipairs(steps or {}) do
    if (r[6] or 0) >= level then
      local prev = steps[i - 1]
      return (prev and prev[8]) or r[8] or 0
    end
  end
  local last = steps and steps[#steps]
  return (last and last[8]) or 0
end

-- summary of a finished (or partial) simulation
function Sim.Summary(st)
  -- only the zones where you really spend time (at least 3% of the steps and 10 steps): passing through does not count
  local total = 0
  for _, n in pairs(st.zoneSteps) do total = total + n end
  local minSteps = math.max(10, total * 0.03)
  local zones = {}
  for z, n in pairs(st.zoneSteps) do
    if n >= minSteps then
      -- level range where most of the time is spent (5th-80th percentile), not the odd return later on
      local h, lo, hi, acc = st.zoneHist[z], nil, nil, 0
      for lvl = 1, 80 do
        local c = h[lvl]
        if c then
          acc = acc + c
          if not lo and acc >= n * 0.05 then lo = lvl end
          if not hi and acc >= n * 0.80 then hi = lvl end
        end
      end
      zones[#zones + 1] = { z = z, name = OFA.Zones[z].name, from = lo or st.zoneLv[z][1], to = hi or st.zoneLv[z][2], steps = n }
    end
  end
  table.sort(zones, function(a, b)
    if a.from ~= b.from then return a.from < b.from end
    return st.zoneFirst[a.z] < st.zoneFirst[b.z]
  end)
  return {
    hours = Sim.TimeTo(st.steps, OFA.MAX_LEVEL or 60) / 3600, quests = st.quests, dungeons = st.dungeons, zones = zones,
    fromLevel = st.startLevel, toLevel = st.ctx.level, reached = st.ctx.level >= (OFA.MAX_LEVEL or 60),
    firstStops = st.firstStops or {},
    progress = st.done and 1 or math.min(0.97, (st.ctx.level - st.startLevel) / math.max(1, (OFA.MAX_LEVEL or 60) - st.startLevel)),
  }
end

function Sim.RunSync(ctx)
  local st = Sim.New(ctx)
  while not Sim.Advance(st) do end
  return Sim.Summary(st)
end
