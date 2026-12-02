local ADDON, OFA = ...
local Tr = OFA.T
local R = OFA.Router
local U = OFA.Util
local QL = {}
OFA.QuestList = QL

QL.LABEL = OFA.TT({ todo = "To pick up", doing = "In progress", ready = "To turn in" })

local function objSummary(q)
  local names = {}
  for _, o in ipairs(q.o or {}) do
    if o.name and #names < 2 then names[#names + 1] = o.name end
  end
  return table.concat(names, ", ")
end

local function levelTag(q, lvl, real)
  local ql = real or ((q.lvl and q.lvl > 0) and q.lvl or lvl)
  if q.inst then return "[" .. ql .. "D]" end
  if q.elite then return "[" .. ql .. "+]" end
  return tostring(ql)
end

-- quest row: state (todo/doing/ready) and point for the "Go" button
local function makeRow(q, state, ctx, b)
  local act = ctx.active and ctx.active[q.id]
  local real = act and act.level and act.level > 0 and act.level or nil
  local r = {
    q = q, id = q.id, name = q.name, lvl = real or q.lvl, tag = levelTag(q, ctx.level, real),
    npc = q.s and q.s.n, state = state, b = b, inst = q.inst, zone = q.P and q.P.z,
  }
  local turn = q.f and q.f.n
  local pt
  if state == "todo" then
    pt = q.P
    r.sub = turn and (Tr("Turn in to: ") .. turn) or ""
  elseif state == "doing" then
    pt = q.O or q.P or q.F
    local what = objSummary(q)
    if q.inst and OFA.DungeonById[q.inst] then what = Tr("Entrance: ") .. OFA.DungeonById[q.inst].name end
    r.sub = what
    if turn then r.sub = (what ~= "" and (what .. "  -  ") or "") .. Tr("Turn in to: ") .. turn end
  else
    pt = q.F
    r.sub = turn and (Tr("Turn in to: ") .. turn) or ""
  end
  if pt then r.target = { z = pt.z, x = pt.x, y = pt.y } end
  return r
end

-- To-do list: plan quests in route order (+ log quests outside the plan).
-- Quests already turned in do NOT appear (they go to "Completed").
function QL.Build(ctx, plan)
  R.Prepare()
  if plan.capped then return {}, {} end
  local rows, seen = {}, {}
  local function stateOf(q)
    local a = ctx.active[q.id]
    if not a then return "todo" end
    return a.complete and "ready" or "doing"
  end
  for _, s in ipairs(plan.steps) do
    local ids = {}
    if s.kind == "abandon" then ids = {} elseif s.q then ids = { s.q } elseif s.kind == "dungeon" then ids = s.quests or {} end
    for _, id in ipairs(ids) do
      local q = OFA.Data.quests[id]
      if q and not seen[id] and not ctx.completed[id] then
        seen[id] = true
        rows[#rows + 1] = makeRow(q, stateOf(q), ctx, s.b)
      end
    end
  end
  local extra = {}
  for _, q in ipairs(R.all) do
    if ctx.active[q.id] and not seen[q.id] and not ctx.completed[q.id] then
      extra[#extra + 1] = makeRow(q, stateOf(q), ctx, nil)
    end
  end
  return rows, extra
end

function QL.Counts(rows, extra)
  local c = { todo = 0, doing = 0, ready = 0 }
  for _, list in ipairs({ rows, extra or {} }) do
    for _, r in ipairs(list) do c[r.state] = c[r.state] + 1 end
  end
  return c
end

local function relevant(q, ctx)
  if q.fac and ctx.faction and q.fac ~= ctx.faction then return false end
  if q.classes and not U.hasBit(q.classes, ctx.classBit) then return false end
  if q.races and not U.hasBit(q.races, ctx.raceBit) then return false end
  return true
end

-- Completed (turned-in) quests known to the database, sorted by level and name.
function QL.Completed(ctx)
  R.Prepare()
  local out = {}
  for _, q in ipairs(R.all) do
    if ctx.completed[q.id] and relevant(q, ctx) then
      local r = makeRow(q, "done", ctx, nil)
      r.state = "done"
      r.sub = ""
      out[#out + 1] = r
    end
  end
  table.sort(out, function(a, b)
    local la, lb = a.lvl or 0, b.lvl or 0
    if la ~= lb then return la < lb end
    return a.name < b.name
  end)
  return out
end

-- Progress by zone: completed / total (for your character)
function QL.ZoneProgress(ctx)
  R.Prepare()
  local done, total = {}, {}
  for _, q in ipairs(R.all) do
    if q.P and relevant(q, ctx) and not q.inst and not (q.s and q.s.item) then
      local z = q.P.z
      total[z] = (total[z] or 0) + 1
      if ctx.completed[q.id] then done[z] = (done[z] or 0) + 1 end
    end
  end
  local out = {}
  for _, z in ipairs(OFA.ZoneList()) do
    out[#out + 1] = { area = z.area, name = z.name, done = done[z.area] or 0, total = total[z.area] or 0 }
  end
  return out
end

---------------------------------------------------------------- stops (box and itinerary)
-- A stop is what you do in one place, like a guide step:
--   NPC stop       = turn-ins and pick-ups at the same NPC (turn-ins first)
--   objective stop = objectives done in the same area (within OBJ_YD)
--   dungeon stop   = the dungeon run
local OBJ_YD, NPC_YD = 250, 12
local function classOf(s)
  if s.kind == "pickup" or s.kind == "turnin" then return "npc" end
  if s.kind == "bind" or s.kind == "hearth" or s.kind == "abandon" or s.kind == "flight" or s.kind == "train" or s.kind == "vendor" or s.kind == "grind" then return s.kind end
  return s.kind == "dungeon" and "dng" or "obj"
end
function QL.Stops(ctx, plan)
  local stops, cur = {}, nil
  if plan.capped then return stops end
  for _, s in ipairs(plan.steps) do
    local c = classOf(s)
    local same = false
    if cur and cur.class == c and cur.z == s.z and (c == "npc" or c == "obj" or c == "abandon") then
      if c == "abandon" then
        same = true
      elseif c == "npc" then
        same = (s.who and s.who == cur.who) or R.dist(cur, s) <= NPC_YD
      else
        same = cur.b == s.b and R.dist(cur, s) <= OBJ_YD
      end
    end
    if not same then
      cur = { b = s.b, z = s.z, x = s.x, y = s.y, kind = s.kind, class = c, who = s.who, items = {}, npcs = {}, seen = {} }
      stops[#stops + 1] = cur
    end
    cur.items[#cur.items + 1] = s
    if s.who and not cur.seen[s.who] then cur.seen[s.who] = true; cur.npcs[#cur.npcs + 1] = s.who end
  end
  for i, st in ipairs(stops) do
    st.n = i
    if st.class == "npc" then
      -- at the same NPC: turn in first, then accept the follow-ups (but a quest picked up here is turned in after)
      local pickedHere = {}
      for _, it in ipairs(st.items) do if it.kind == "pickup" then pickedHere[it.q] = true end end
      local t, p = {}, {}
      for _, it in ipairs(st.items) do
        if it.kind == "turnin" and not pickedHere[it.q] then t[#t + 1] = it else p[#p + 1] = it end
      end
      for _, it in ipairs(p) do t[#t + 1] = it end
      st.items = t
    end
    local first = st.items[1]
    if first.kind == "dungeon" then
      st.title = first.name
    elseif first.kind == "bind" then
      st.title = (first.inn or Tr("Innkeeper")) .. " (inn)"
    elseif first.kind == "hearth" then
      st.title = Tr("Hearthstone")
    elseif first.kind == "flight" then
      st.title = (first.who or Tr("Flight master")) .. Tr(" (flight master)")
    elseif first.kind == "grind" then
      st.title = (first.who or "?") .. Tr(" (grind)")
    elseif first.kind == "train" then
      st.title = (first.who or Tr("Class trainer")) .. Tr(" (class trainer)")
    elseif first.kind == "vendor" then
      st.title = (first.who or Tr("Merchant")) .. Tr(" (merchant)")
    elseif first.kind == "abandon" then
      st.title = Tr("Quest log full")
    elseif #st.npcs > 0 then
      st.title = table.concat(st.npcs, ", ", 1, math.min(#st.npcs, 2)) .. (#st.npcs > 2 and (" +" .. (#st.npcs - 2)) or "")
    else
      local names = {}
      for _, it in ipairs(st.items) do
        if it.what and it.what ~= "" and #names < 2 then names[#names + 1] = it.what end
      end
      st.title = #names > 0 and table.concat(names, ", ") or (first.name or Tr("Objectives"))
    end
  end
  return stops
end

---------------------------------------------------------------- window: list by zone (like the quest log)
local STATE_RANK = { ready = 1, doing = 2, todo = 3 }
function QL.ByZone(rows, extra)
  local groups, order = {}, {}
  local function add(r)
    local z = r.zone or (r.target and r.target.z) or 0
    local g = groups[z]
    if not g then g = { zone = z, rows = {} }; groups[z] = g; order[#order + 1] = g end
    g.rows[#g.rows + 1] = r
  end
  for _, r in ipairs(rows) do add(r) end
  for _, r in ipairs(extra or {}) do add(r) end
  for _, g in ipairs(order) do
    local idx = {}
    for i, r in ipairs(g.rows) do idx[r] = i end
    table.sort(g.rows, function(a, b)
      local ra, rb = STATE_RANK[a.state] or 9, STATE_RANK[b.state] or 9
      if ra ~= rb then return ra < rb end
      return idx[a] < idx[b]
    end)
  end
  return order
end

-- verb for a quest's objectives (route list, tooltips): what you actually do there, not a generic "Complete"
local OBJ_VERB = OFA.TT({ kill = "Kill", item = "Collect", obj = "Use", trigger = "Go to" })
function QL.ObjectiveVerb(q)
  local o = q and q.o and q.o[1]
  if not o then return Tr("Do") end
  if o.buy then return Tr("Buy") end
  return OBJ_VERB[o.t] or Tr("Do")
end
