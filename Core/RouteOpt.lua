local ADDON, OFA = ...
-- Second optimization pass over the whole route (after Simulate built it group by group).
-- The planner chooses one group of quests at a time, so it can leave quests of an area behind and come back for them
-- later (back and forth). This pass moves WHOLE groups (or-opt) to shorten the trips, and accepts a move only if:
--   * every quest is still picked up before its objectives and its turn-in;
--   * quest chains hold (a quest is picked up after its prerequisites are turned in);
--   * you have the level for every quest you pick up (levels are recomputed from the XP along the new order);
--   * the quest log never goes over the limit.
-- Then times and levels of every step are recomputed. Runs in small chunks (one per frame in game).
local O = {}
OFA.RouteOpt = O

local WINDOW = 60          -- a stop can move this many stops earlier or later
local SEGMENT = 8          -- up to this many consecutive stops move together (a whole excursion)
local MAX_PASSES = 3
O.MAX_PASSES = MAX_PASSES

-- route records: { kind, q, z, x, y, lvl, bundle, t, xp, inst, quests }
local function pt(r) return { z = r[3], x = r[4], y = r[5] } end

local function dist(a, b)
  if not (a and b) then return 0 end
  return OFA.Router.travel(pt(a), pt(b))
end

-- stops: consecutive steps of one group at the same place (same zone, within STOP_YD of the stop's first step).
-- They move as a whole: a stop is where you go and what you do there.
local STOP_YD = 250
local function yd(a, b)
  if a[3] ~= b[3] then return 1e9 end
  local Z = OFA.Zones[a[3]]
  return math.sqrt((a[4] - b[4]) ^ 2 + (a[5] - b[5]) ^ 2) * (((Z and Z.yd) or 3500) / 100)
end
local function makeBlocks(steps)
  local blocks, cur = {}, nil
  for i, r in ipairs(steps) do
    if not cur or cur.b ~= r[7] or yd(cur.steps[1], r) > STOP_YD then
      cur = { b = r[7], steps = {} }
      blocks[#blocks + 1] = cur
    end
    cur.steps[#cur.steps + 1] = r
  end
  for _, bl in ipairs(blocks) do
    bl.first, bl.last = bl.steps[1], bl.steps[#bl.steps]
    bl.xp = 0
    for _, r in ipairs(bl.steps) do if r[1] == "turnin" and r[9] then bl.xp = bl.xp + r[9] end end
  end
  return blocks
end

local function toNext(lvl) return OFA.XP.toNext[lvl] or 1e12 end

local function addXP(lvl, xp, amount)
  xp = xp + amount
  while lvl < (OFA.MAX_LEVEL or 60) and xp >= toNext(lvl) do xp = xp - toNext(lvl); lvl = lvl + 1 end
  return lvl, xp
end

-- state: { blocks, start = {lvl, xp, log}, logMax, maxOver, pass, i, improved, saved }
function O.New(steps, startLevel, startXP, logStart, logMax, maxOver)
  local st = {
    blocks = makeBlocks(steps), lvl0 = startLevel or 1, xp0 = startXP or 0, log0 = logStart or 0,
    logMax = logMax or 20, maxOver = (maxOver or 2) + 1, pass = 1, i = 1, improved = false, saved = 0, moves = 0,
  }
  -- quests turned in by the route (for the chains): a prerequisite with no turn-in in the route was done before
  st.turnedBy = {}
  for _, bl in ipairs(st.blocks) do
    for _, r in ipairs(bl.steps) do if r[1] == "turnin" then st.turnedBy[r[2]] = true end end
  end
  return st
end

-- prefix state (level, xp, quest log count) at the start of every block, for the current order
local function prefixes(st)
  local lv, xp, log = st.lvl0, st.xp0, st.log0
  local pre = {}
  for k, bl in ipairs(st.blocks) do
    pre[k] = { lv, xp, log }
    for _, r in ipairs(bl.steps) do
      if r[1] == "pickup" then log = log + 1
      elseif r[1] == "turnin" then log = log - 1; lv, xp = addXP(lv, xp, r[9] or 0)
      elseif r[1] == "grind" then lv, xp = addXP(lv, xp, r[9] or 0) end
    end
  end
  return pre
end

-- quest -> position of the block with its pickup / turn-in, for the current order
local function positions(st)
  local P, T, Ob = {}, {}, {}
  for k, bl in ipairs(st.blocks) do
    for _, r in ipairs(bl.steps) do
      if r[1] == "pickup" then P[r[2]] = P[r[2]] or k
      elseif r[1] == "turnin" then T[r[2]] = T[r[2]] or k
      elseif r[1] == "objective" then Ob[r[2]] = Ob[r[2]] or k
      elseif r[1] == "dungeon" then for _, d in ipairs(r[11] or {}) do Ob[d] = Ob[d] or k end end
    end
  end
  return P, T, Ob
end

-- is the order valid inside the window [a, b] (list = the blocks of the window in the new order)?
-- Outside the window nothing changes, so only the window is checked.
local function valid(st, list, a, pre, P, T, Ob)
  local lv, xp, log = pre[a][1], pre[a][2], pre[a][3]
  local picked, turned, objDone = {}, {}, {}
  -- stage of a quest before the window: picked up and/or turned in earlier
  local function pickedBefore(q) return (P[q] and P[q] < a) or false end
  local function turnedBefore(q) return (T[q] and T[q] < a) or false end
  local function preDone(p)
    if turned[p] or turnedBefore(p) then return true end
    return not st.turnedBy[p]          -- not turned in by the route: done before it (or never needed)
  end
  for _, bl in ipairs(list) do
    for _, r in ipairs(bl.steps) do
      local kind, id = r[1], r[2]
      if kind == "pickup" then
        local q = OFA.Data.quests[id]
        if q then
          if (q.min or 1) > lv then return false end
          -- not harder than the route already accepted for it (the planner may have relaxed the limit there)
          if (q.lvl or 0) - lv > math.max(st.maxOver, (q.lvl or 0) - (r[6] or lv)) then return false end
          if q.preAll then for _, p in ipairs(q.preAll) do if not preDone(p) then return false end end end
          if q.pre then
            local any = false
            for _, p in ipairs(q.pre) do if preDone(p) then any = true; break end end
            if not any then return false end
          end
        end
        picked[id] = true
        log = log + 1
        if log > st.logMax then return false end
      elseif kind == "objective" then
        if P[id] and not (picked[id] or pickedBefore(id)) then return false end
        objDone[id] = true
      elseif kind == "turnin" then
        if P[id] and not (picked[id] or pickedBefore(id)) then return false end
        if Ob[id] and not (objDone[id] or Ob[id] < a) then return false end
        turned[id] = true
        log = log - 1
        lv, xp = addXP(lv, xp, r[9] or 0)
      elseif kind == "grind" then
        lv, xp = addXP(lv, xp, r[9] or 0)
      elseif kind == "abandon" then
        if P[id] and not (picked[id] or pickedBefore(id)) then return false end
        log = log - 1
      elseif kind == "dungeon" then
        for _, d in ipairs(r[11] or {}) do
          if P[d] and not (picked[d] or pickedBefore(d)) then return false end
          objDone[d] = true
        end
      end
    end
  end
  return true
end

-- one chunk of work: tries to move the stops i..i+L-1 (L = 1..SEGMENT: a single stop or a whole excursion) to a
-- better place in the window. Returns true when finished.
-- budget: number of tries, or (in game) the time slice in milliseconds when debugprofilestop exists
function O.Step(st, budget, ms)
  budget = budget or 25
  local clock = ms and debugprofilestop
  local t0 = clock and debugprofilestop()
  local B = st.blocks
  local n = #B
  if st.pass > MAX_PASSES or n < 4 then return true end
  OFA.Router.SetLevel(1)              -- distances compared at the same speed
  local pre, P, T, Ob = st.pre, st.P, st.T, st.Ob
  if not pre then pre = prefixes(st); P, T, Ob = positions(st); st.pre, st.P, st.T, st.Ob = pre, P, T, Ob end
  while budget > 0 do
    if clock then
      if debugprofilestop() - t0 > ms then return false end
    else
      budget = budget - 1
    end
    local i = st.i
    if i > n then
      if not st.improved then st.pass = MAX_PASSES + 1; return true end
      st.pass, st.i, st.improved = st.pass + 1, 1, false
      if st.pass > MAX_PASSES then return true end
      i = 1
    end
    st.i = i + 1
    local best
    for L = 1, math.min(SEGMENT, n - i + 1) do
      local s1, s2 = B[i], B[i + L - 1]
      local prev, nxt = B[i - 1], B[i + L]
      -- taking the segment out saves the trips to and from it
      local removeGain = (prev and dist(prev.last, s1.first) or 0) + (nxt and dist(s2.last, nxt.first) or 0)
        - ((prev and nxt) and dist(prev.last, nxt.first) or 0)
      if removeGain > 30 then
        for j = math.max(1, i - WINDOW), math.min(n + 1, i + L + WINDOW) do
          if j % 16 == 0 then OFA.Util.Yield() end
          if j < i or j > i + L then
            -- insert between B[j-1] and B[j] (indices in the current order)
            local a, c = B[j - 1], B[j]
            local addCost = (a and dist(a.last, s1.first) or 0) + (c and dist(s2.last, c.first) or 0)
              - ((a and c) and dist(a.last, c.first) or 0)
            local gain = removeGain - addCost
            if gain > 30 and (not best or gain > best.gain) then
              local list, lo = {}, nil
              if j < i then
                for k = i, i + L - 1 do list[#list + 1] = B[k] end
                for k = j, i - 1 do list[#list + 1] = B[k] end
                lo = j
              else
                for k = i + L, j - 1 do list[#list + 1] = B[k] end
                for k = i, i + L - 1 do list[#list + 1] = B[k] end
                lo = i
              end
              if valid(st, list, lo, pre, P, T, Ob) then best = { gain = gain, j = j, L = L } end
            end
          end
        end
      end
    end
    if best then
      local seg = {}
      for k = 1, best.L do seg[k] = table.remove(B, i) end
      local at = best.j > i and best.j - best.L or best.j
      for k = best.L, 1, -1 do table.insert(B, at, seg[k]) end
      st.improved, st.saved, st.moves = true, st.saved + best.gain, st.moves + 1
      pre = prefixes(st); P, T, Ob = positions(st); st.pre, st.P, st.T, st.Ob = pre, P, T, Ob
    end
  end
  return false
end

-- the steps in the new order, with times and levels recomputed (actions keep their own duration)
function O.Steps(st, origSteps)
  -- duration of each step's action (work, pick-up, turn-in), from the original timing
  local dur = {}
  for k, r in ipairs(origSteps) do
    local prev = origSteps[k - 1]
    OFA.Router.SetLevel(r[6] or 1)
    local tr = prev and dist(prev, r) or 0
    dur[r] = math.max(0, (r[8] or 0) - ((prev and prev[8]) or 0) - tr)
  end
  local out, t, lv, xp, prev = {}, 0, st.lvl0, st.xp0, nil
  for _, bl in ipairs(st.blocks) do
    for _, r in ipairs(bl.steps) do
      OFA.Router.SetLevel(lv)
      t = t + (prev and dist(prev, r) or 0) + (dur[r] or 0)
      local c = { r[1], r[2], r[3], r[4], r[5], lv, r[7], math.floor(t + 0.5), r[9], r[10], r[11] }
      if r[1] == "turnin" then lv, xp = addXP(lv, xp, r[9] or 0)
      elseif r[1] == "grind" then c[11] = lv + 1; lv, xp = addXP(lv, xp, r[9] or 0) end
      out[#out + 1] = c
      prev = r
    end
  end
  return out, t
end
