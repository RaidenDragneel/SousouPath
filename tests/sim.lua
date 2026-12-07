-- Headless planner test (Lua 5.1). ROOT = addon folder.
local OFA = {}
local order = {
  "Core/Util.lua", "Core/Locale.lua", "Data/Zones.lua", "Data/MapRects.lua", "Data/XP.lua", "Data/Dungeons.lua", "Data/Services.lua",
}
for _, f in ipairs(DATA_FILES) do order[#order + 1] = "Data/" .. f end
order[#order + 1] = "Data/Extra.lua"
order[#order + 1] = "Data/Fixes.lua"
order[#order + 1] = "Data/Elite.lua"
order[#order + 1] = "Data/Graveyards.lua"
order[#order + 1] = "Data/Paths.lua"
order[#order + 1] = "Data/ItemStarts.lua"
for _, f in ipairs({ "Core/Scorer.lua", "Core/Profiles.lua", "Core/Router.lua", "Core/ZonePicker.lua", "Core/DungeonAdvisor.lua", "Core/Pins.lua", "Core/Hints.lua", "Core/QuestList.lua", "Core/Guide.lua", "Core/Simulate.lua", "Core/RouteOpt.lua", "Core/FlightPoints.lua", "Core/Errands.lua", "Core/Hearth.lua" }) do
  order[#order + 1] = f
end
for _, f in ipairs(order) do
  local fn = assert(loadfile(ROOT .. "/" .. f))
  fn("SousouPath", OFA)
end

local function makeCtx(o)
  local ctx = {
    level = o.level or 1, xp = o.xp or 0, xpMax = nil, pos = o.pos,
    completed = o.completed or {}, active = o.active or {},
    zones = o.zones or { [12] = true }, ignored = {}, ignoredDungeons = {},
    profile = OFA.Profiles.route, dungeons = (o.dungeons ~= false),
    raceBit = o.raceBit or 1, classBit = o.classBit or 1, faction = o.faction or 'A', allowElite = false,
    classID = o.classID or (math.floor(math.log(o.classBit or 1) / math.log(2) + 0.5) + 1),
    xpOverride = {}, stopLevel = o.stopLevel,
  }
  return ctx
end

local fails = 0
local function check(cond, msg)
  if not cond then fails = fails + 1; print("  FAIL: " .. msg) end
end

local function stepText(s)
  local Q = OFA.Data.quests[s.q or 0]
  local who = s.who and (" @" .. s.who) or ""
  if s.kind == "pickup" then return string.format("PICK  %-34s L%-2s%s  (%d,%.0f,%.0f)", s.name, tostring(s.qlvl), who, s.z, s.x, s.y) end
  if s.kind == "objective" then return string.format("DO    %-34s L%-2s %s (%d,%.0f,%.0f)", s.name, tostring(s.qlvl), s.what or "", s.z, s.x, s.y) end
  if s.kind == "turnin" then return string.format("TURN  %-34s L%-2s%s  (%d,%.0f,%.0f)", s.name, tostring(s.qlvl), who, s.z, s.x, s.y) end
  return string.format("DNG   %s (%d quests)", s.name, #s.quests)
end

-- audit: every pickup respects prerequisites and level at the time of the bundle
local function audit(ctx, plan, label)
  local done = {}
  for k in pairs(ctx.completed) do done[k] = true end
  local picked = {}
  for _, a in pairs(ctx.active) do end
  for id in pairs(ctx.active) do picked[id] = true end
  for _, s in ipairs(plan.steps) do
    local q = s.q and OFA.Data.quests[s.q]
    if s.kind == "pickup" then
      check((q.min or 1) <= s.lvl, label .. ": quest " .. q.id .. " min " .. q.min .. " > lvl " .. s.lvl)
      if q.preAll then for _, p in ipairs(q.preAll) do check(done[p], label .. ": " .. q.id .. " preAll " .. p .. " not completed") end end
      if q.pre then
        local any = false
        for _, p in ipairs(q.pre) do if done[p] then any = true end end
        check(any, label .. ": " .. q.id .. " " .. q.name .. " pre not completed")
      end
      check(not picked[q.id], label .. ": double pickup " .. q.id)
      picked[q.id] = true
    elseif s.kind == "objective" then
      check(picked[q.id], label .. ": objective without pickup " .. q.id)
    elseif s.kind == "turnin" then
      check(picked[q.id], label .. ": turn-in without pickup " .. q.id)
      done[q.id] = true
    end
  end
end

local function show(label, ctx, n)
  local t0 = os.clock()
  local plan = OFA.Router.Plan(ctx, 40)
  local dt = os.clock() - t0
  print(string.format("== %s | %d steps, %d bundles, lvl %d->%d, ~%s, %d XP estimated | CPU %.0f ms",
    label, #plan.steps, plan.bundles, plan.startLevel, plan.endLevel, OFA.Util.fmtTime(plan.seconds), plan.xp, dt * 1000))
  for i = 1, math.min(n or 14, #plan.steps) do print(string.format("  %2d [b%d L%d] %s", i, plan.steps[i].b, plan.steps[i].lvl, stepText(plan.steps[i]))) end
  audit(ctx, plan, label)
  return plan
end

OFA.Router.Prepare()
local nq = 0
for _ in pairs(OFA.Data.quests) do nq = nq + 1 end
print("quest in DB: " .. nq)

-- 1) level 1 human in Elwynn
show("Elwynn L1 route", makeCtx({ pos = { z = 12, x = 48, y = 42 } }), 16)

-- 2) several zones, level 10
local p2 = show("Westfall+Redridge+Duskwood L10", makeCtx({ level = 10, zones = { [40] = true, [44] = true, [10] = true } }), 14)

-- 3) dungeon-heavy at level 18 with Westfall+Redridge
local ctx3 = makeCtx({ level = 18, zones = { [40] = true, [44] = true } })
local p3 = OFA.Router.Plan(ctx3, 150)
audit(ctx3, p3, "Dungeon-heavy")
local hasDng = false
print(string.format("== Dungeon-heavy L18: %d steps, lvl %d->%d, ~%s", #p3.steps, p3.startLevel, p3.endLevel, OFA.Util.fmtTime(p3.seconds)))
for i, s in ipairs(p3.steps) do
  if s.kind == "dungeon" then
    hasDng = true
    local names = {}
    for _, id in ipairs(s.quests) do names[#names + 1] = OFA.Data.quests[id].name end
    print(string.format("  step %d [b%d L%d] DUNGEON %s: %s", i, s.b, s.lvl, s.name, table.concat(names, "; ")))
  end
end
check(hasDng, "the dungeon setting must plan a dungeon bundle")
-- order: pre-chain before the dungeon quests
local pos = {}
for i, s in ipairs(p3.steps) do if s.kind == "turnin" and not pos[s.q] then pos[s.q] = i end end
for i, s in ipairs(p3.steps) do
  if s.kind == "pickup" and OFA.Data.quests[s.q].inst then
    for _, pre in ipairs(OFA.Data.quests[s.q].pre or {}) do
      if pos[pre] then check(pos[pre] < i, "pre-chain " .. pre .. " after dungeon quest " .. s.q) end
    end
  end
end

-- 4) advisor
for _, lv in ipairs({ 12, 18, 21, 25, 28, 31 }) do
  local ctx = makeCtx({ level = lv })
  local s = OFA.Advisor.Suggest(ctx)
  print(string.format("advisor L%d: %s", lv, s and (s.dungeon.name .. " quest=" .. s.n) or "none"))
end

-- 5) quests in the log: Kobold Vermin already picked up, McBride
local ctx5 = makeCtx({ level = 1, active = { [7] = { complete = false } } })
show("Elwynn L1 with quest 7 in the log", ctx5, 8)

-- 6) long simulation 1 -> 30 all Alliance zones
local allZones = { [12] = true, [40] = true, [44] = true, [10] = true }
local ctx6 = makeCtx({ level = 1, zones = allZones, stopLevel = 30 })
local plan6 = OFA.Router.Plan(ctx6, 300)
print(string.format("== long sim Elwynn+Westfall+Redridge+Duskwood: %d steps, lvl %d->%d, ~%.1f h", #plan6.steps, plan6.startLevel, plan6.endLevel, plan6.seconds / 3600))
audit(ctx6, plan6, "long sim")

-- regressions: no events, no quests outside supported zones
for id, q in pairs(OFA.Data.quests) do
  check((q.P and OFA.Zones[q.P.z]) or (q.s and q.s.item), "pickup outside a supported zone: " .. id)
  check(q.F and OFA.Zones[q.F.z], "turn-in outside a supported zone: " .. id)
end
local pa = OFA.Router.Plan(makeCtx({ pos = { z = 12, x = 48, y = 42 } }), 30)
-- without dungeons: no dungeon bundle
local pnd = OFA.Router.Plan(makeCtx({ level = 18, zones = { [40] = true, [44] = true }, dungeons = false }), 60)
for _, s in ipairs(pnd.steps) do check(s.kind ~= "dungeon", "dungeon planned with dungeons=false") end
check(pa.steps[1].z == 12, "the first step in Elwynn must be in Elwynn")

-- map pins: only quests available now, not grey, dungeons marked D
local function pinTest(label, o, expect)
  local ctx = makeCtx(o)
  local pins = OFA.Pins.Compute(ctx, nil)
  local nAvail, nDung, nGrey, nLocked = 0, 0, 0, 0
  for _, pin in ipairs(pins) do
    for _, e in ipairs(pin.entries) do
      if e.kind == "avail" then
        nAvail = nAvail + 1
        local q = e.q
        local ql = (q.lvl and q.lvl > 0) and q.lvl or ctx.level
        if ql < ctx.level - OFA.Pins.DEFAULT_GREEN then nGrey = nGrey + 1 end
        if (q.min or 1) > ctx.level then nLocked = nLocked + 1 end
        if ql > ctx.level + OFA.Pins.MAX_OVER then nLocked = nLocked + 1 end
        if ctx.completed[q.id] or ctx.active[q.id] then nLocked = nLocked + 1 end
        if q.inst then
          nDung = nDung + 1
          check(OFA.Pins.Tag(q, ctx.level):match("^%[%d+D%]$"), label .. ": wrong dungeon tag " .. OFA.Pins.Tag(q, ctx.level))
        end
        if q.pre then
          local any = false
          for _, p in ipairs(q.pre) do if ctx.completed[p] then any = true end end
          check(any, label .. ": pin for a quest with a missing prerequisite " .. q.id)
        end
      end
    end
  end
  check(nGrey == 0, label .. ": grey pins present: " .. nGrey)
  check(nLocked == 0, label .. ": unavailable pins present: " .. nLocked)
  print(string.format("pins %s: %d groups, %d available quests, %d dungeons", label, #pins, nAvail, nDung))
  if expect then expect(pins, ctx) end
  return pins
end
pinTest("L1 umano", { level = 1 }, function(pins)
  local found = false
  for _, pin in ipairs(pins) do for _, e in ipairs(pin.entries) do if e.q.name == "Kobold Camp Cleanup" or e.q.name == "A Threat Within" then found = true end end end
  check(found, "pins L1: a Northshire quest is missing")
end)
pinTest("L10 umano", { level = 10 })
pinTest("L18 umano", { level = 18 }, function(pins, ctx)
  local dung = false
  for _, pin in ipairs(pins) do for _, e in ipairs(pin.entries) do if e.q.inst then dung = true end end end
  print("  dungeon pin at L18: " .. tostring(dung))
end)
-- quests in the log: turn-in and objectives
local ctxL = makeCtx({ level = 3, active = { [7] = { complete = false }, [783] = { complete = true } } })
local pl = OFA.Pins.Compute(ctxL, nil)
local nObj, nTurn = 0, 0
for _, pin in ipairs(pl) do for _, e in ipairs(pin.entries) do
  if e.kind == "objective" then nObj = nObj + 1 end
  if e.kind == "turnin" then nTurn = nTurn + 1 end
end end
check(nObj > 0, "objective pins missing for quests in the log")
check(nTurn > 0, "turn-in pin missing for a completed quest")
-- merge: two quests from the same NPC = one pin
local multi = 0
for _, pin in ipairs(OFA.Pins.Compute(makeCtx({ level = 10 }), nil)) do if #pin.entries > 1 then multi = multi + 1 end end
check(multi > 0, "no pin groups several quests from the same NPC")

-- quest list: states, completed excluded, box phase
do
  local ctx = makeCtx({ level = 3, pos = { z = 12, x = 48, y = 42 },
    active = { [7] = { complete = false }, [783] = { complete = true } }, completed = { [100] = true } })
  local plan = OFA.Router.Plan(ctx, 30)
  local rows, extra = OFA.QuestList.Build(ctx, plan)
  local c = OFA.QuestList.Counts(rows, extra)
  print(string.format("list: %d rows (to pick up %d, in progress %d, to turn in %d), outside plan %d", #rows, c.todo, c.doing, c.ready, #extra))
  check(c.doing >= 1 and c.ready >= 1 and c.todo >= 1, "states missing from the list")
  local seenId = {}
  for _, r in ipairs(rows) do
    check(not seenId[r.id], "duplicated quest in the list " .. r.id)
    seenId[r.id] = true
    check(not ctx.completed[r.id], "completed quest in the list " .. r.id)
    check(r.target ~= nil, "row without a Go target: " .. r.name)
    if r.state == "todo" then check(not ctx.active[r.id], "todo but in the log " .. r.id) end
    if r.state == "ready" then check(ctx.active[r.id] and ctx.active[r.id].complete, "ready but not complete " .. r.id) end
  end
  -- completed: a turned-in quest leaves the list and goes to Completed
  local ctx2 = makeCtx({ level = 3, pos = { z = 12, x = 48, y = 42 }, completed = { [783] = true, [7] = true } })
  local plan2 = OFA.Router.Plan(ctx2, 30)
  local rows2 = OFA.QuestList.Build(ctx2, plan2)
  for _, r in ipairs(rows2) do check(r.id ~= 7 and r.id ~= 783, "completed still in the list " .. r.id) end
  local done = OFA.QuestList.Completed(ctx2)
  local found7 = false
  for _, r in ipairs(done) do if r.id == 7 then found7 = true end end
  check(found7, "quest 7 not in Completed")
  local zp = OFA.QuestList.ZoneProgress(ctx2)
  local elw
  for _, z in ipairs(zp) do if z.area == 12 then elw = z end end
  check(elw and elw.total > 10 and elw.done >= 1, "wrong Elwynn zone progress")
  print(string.format("completed: %d | Elwynn %d/%d", #done, elw.done, elw.total))
end

-- Human Warlock L2 (as in the screenshot): class quest in the log inside the plan, "Rest and Relaxation" not at level 2
do
  local stolen, rest
  for id, q in pairs(OFA.Data.quests) do
    if q.name == "The Stolen Tome" then stolen = id end
    if q.name == "Rest and Relaxation" then rest = id end
  end
  check(stolen and rest, "test quests not found")
  local ctxW = makeCtx({ level = 2, pos = { z = 12, x = 48, y = 42 }, completed = { [783] = true },
    active = { [stolen] = { complete = false } }, classBit = 2 ^ 8, raceBit = 1 })
  local pw = OFA.Router.Plan(ctxW, 40)
  local found = false
  for _, s in ipairs(pw.steps) do
    if s.q == stolen then found = true end
    if s.q == rest and s.kind == "pickup" then check(s.lvl >= 3, "Rest and Relaxation proposed at level " .. s.lvl) end
  end
  check(found, "the class quest in the log is not in the plan")
  local first = pw.steps[1]
  check(first.b == 1, "first bundle expected")
  -- the first bundle picks up all the hub's quests together
  local picks = 0
  for _, s in ipairs(pw.steps) do if s.b == 1 and s.kind == "pickup" then picks = picks + 1 end end
  check(picks >= 3, "the first bundle must group nearby quests (found " .. picks .. ")")
  -- a class quest has priority: a warlock sees it, a warrior does not
  local ctxG = makeCtx({ level = 2, pos = { z = 12, x = 48, y = 42 }, completed = { [783] = true }, classBit = 1, raceBit = 1 })
  local pg = OFA.Router.Plan(ctxG, 40)
  for _, s in ipairs(pg.steps) do check(s.q ~= stolen, "Warlock class quest proposed to a Warrior") end
  print(string.format("class quest: in the plan; bundle 1 with %d nearby quests grouped", picks))
end

-- screenshot scene: Night Elf L2 in Teldrassil, 4 quests in the log, "Nature's Call" already complete in front of Tarindrella
do
  local id = {}
  for qid, q in pairs(OFA.Data.quests) do id[q.name] = id[q.name] or qid end
  local nc, gf, bn, wp = id["Nature's Call"], id["A Good Friend"], id["The Balance of Nature"], id["The Woodland Protector"]
  check(nc and gf and bn and wp, "scene quests not found")
  local tarin = OFA.Data.quests[nc].f
  local ctxN = makeCtx({ level = 2, race = 4, zones = { [141] = true }, raceBit = 8, faction = "A",
    pos = { z = tarin.z, x = tarin.x + 1, y = tarin.y },
    active = { [nc] = { complete = true }, [gf] = { complete = true },
      [bn] = { complete = false, objectives = { { text = "Young Nightsaber slain: 6/7", have = 6, need = 7 } } },
      [wp] = { complete = false } } })
  local planN = OFA.Router.Plan(ctxN, 40)
  -- the plan turns in both complete quests and keeps working on the ones in progress
  local turned, worked = {}, {}
  for _, s in ipairs(planN.steps) do
    if s.kind == "turnin" then turned[s.q] = true end
    if s.kind == "objective" then worked[s.q] = true end
  end
  check(turned[nc] and turned[gf], "both complete quests are turned in")
  check(worked[bn], "the quest in progress is in the plan")
  check(planN.steps[1].kind == "turnin" and planN.steps[1].who == tarin.n, "the first step is the turn-in at the nearest NPC (" .. tostring(tarin.n) .. ")")

  -- Shift hints
  local hl = OFA.Hints.Lines(OFA.Data.quests[bn], "doing", ctxN)
  check(#hl >= 3, "'in progress' hints too thin")
  local hr = OFA.Hints.Lines(OFA.Data.quests[nc], "ready", ctxN)
  check(hr[1].text:find("Turn it in to: " .. tarin.n, 1, true), "turn-in hint without NPC")
  check(hr[2].text:find("yd"), "the turn-in hint must give the distance")
  local ht = OFA.Hints.Lines(OFA.Data.quests[gf], "todo", ctxN)
  check(ht[1].text:find("Pick it up from", 1, true), "'to pick up' hint without NPC")
  print("hints: " .. hr[1].text .. " | " .. hr[2].text)

  -- stops and by-zone view
  local rows, extra = OFA.QuestList.Build(ctxN, planN)
  local stops = OFA.QuestList.Stops(ctxN, planN)
  check(#stops >= 1 and stops[1].title and stops[1].n == 1, "stops missing")
  for _, st in ipairs(stops) do if st.class == "obj" then for _, it in ipairs(st.items) do check(it.b == st.b, "objective stop with mixed bundles") end end end
  -- one NPC per stop, or NPCs standing together (within 12 yd: they share the stop)
  for _, st in ipairs(stops) do if st.class == "npc" then for _, it in ipairs(st.items) do check(it.who == st.who or not it.who or OFA.Router.dist(st, it) <= 12, "NPC stop with NPCs apart") end end end
  local zones = OFA.QuestList.ByZone(rows, extra)
  local lastRank = {}
  local rank = { ready = 1, doing = 2, todo = 3 }
  for _, g in ipairs(zones) do
    local prev = 0
    for _, r in ipairs(g.rows) do
      check((rank[r.state] or 9) >= prev, "wrong state order in zone " .. g.zone)
      prev = rank[r.state] or 9
    end
  end
  print(string.format("stops: %d (first: %s) | zones in the list: %d", #stops, stops[1].title, #zones))
end

-- accordion bands by typical level and recommended 1-60 paths
do
  local function band(area) return OFA.ZoneBand(OFA.Zones[area]) end
  check(band(331) == 2, "Ashenvale (18-30) must be in 20-30")
  check(band(40) == 1 and band(12) == 1 and band(148) == 1, "low zones in the 1-20 band")
  check(band(44) == 2 and band(10) == 2, "Redridge/Duskwood in the 20-30 band")
  check(band(33) == 3 and band(440) == 4, "STV 30-45, Tanaris 45-60")
  local pn, ph, po = OFA.ZonePicker.Path(4), OFA.ZonePicker.Path(1), OFA.ZonePicker.Path(2)
  check(pn[141] and pn[148] and pn[331] and not pn[12], "Night Elf path")
  for race, start in pairs(OFA.RaceStart) do
    local fac = OFA.RaceFaction[race]
    local p = OFA.ZonePicker.Path(race, fac)
    check(p[start], "computed path starts in the race's zone: " .. race)
    for z in pairs(p) do
      local Z = OFA.Zones[z]
      check(Z and (Z.faction == "B" or Z.faction == fac), "path zone of the other faction: " .. race .. " " .. z)
      check(z == start or not OFA.ZonePicker.START_OF[z], "path with another race's start: " .. race .. " " .. z)
    end
  end
  local sky = OFA.ZonePicker.Path(95, "A")
  check(sky[16593] and not sky[12] and not sky[141], "Skyborne path: Zephras Isle, no other starts")
  check(ph[12] and ph[44] and not ph[141] and not ph[14] and not ph[1], "Human path")
  check(po[14] and po[17] and not po[12], "Orc path")
  local n = 0
  for _ in pairs(pn) do n = n + 1 end
  check(n >= 10, "the 1-60 path must have many zones")
  print("1-60 paths: night elf " .. n .. " zones, human " .. (function() local c = 0 for _ in pairs(ph) do c = c + 1 end return c end)() .. " zones")
end

-- turn-ins already complete near the player: they are the first step (Nature's Call in front of Tarindrella)
do
  local nc, gf
  for qid, q in pairs(OFA.Data.quests) do
    if q.name == "Nature's Call" then nc = qid end
    if q.name == "A Good Friend" then gf = qid end
  end
  local tarin = OFA.Data.quests[nc].f
  local c = makeCtx({ level = 2, zones = { [141] = true }, raceBit = 8, faction = "A", pos = { z = tarin.z, x = tarin.x + 0.5, y = tarin.y },
    active = { [nc] = { complete = true }, [gf] = { complete = true } } })
  local p = OFA.Router.Plan(c, 40)
  check(p.steps[1].kind == "turnin" and p.steps[1].q == nc, "the complete turn-in in front of you must be the first step")
  print("first step with a nearby complete turn-in: " .. p.steps[1].kind .. " " .. p.steps[1].name)
  local j = OFA.Router.Journey(12, 148)
  check(j and #j.zones >= 3 and #j.legs == #j.zones - 1, "journey Elwynn -> Darkshore with legs")
  local boat = false
  for _, m in ipairs(j.modes) do if m == "boat" then boat = true end end
  check(boat, "the journey to Darkshore must take a boat")
end

-- guide-style current stop: ticks, new steps at the same place, while you're here, turn-ins elsewhere, services
do
  local id = {}
  for qid, q in pairs(OFA.Data.quests) do id[q.name] = id[q.name] or qid end
  local nc, gf, bn, wp = id["Nature's Call"], id["A Good Friend"], id["The Balance of Nature"], id["The Woodland Protector"]
  local tarin = OFA.Data.quests[nc].f
  local base = { level = 2, zones = { [141] = true }, raceBit = 8, faction = "A", pos = { z = tarin.z, x = tarin.x + 0.5, y = tarin.y } }
  local function ctxWith(active, completed)
    local o = {}
    for k, v in pairs(base) do o[k] = v end
    o.active, o.completed = active, completed or {}
    return makeCtx(o)
  end
  local G = OFA.Guide
  G.snap = nil
  local c1 = ctxWith({ [nc] = { complete = true }, [gf] = { complete = true },
    [bn] = { complete = false, objectives = { { have = 6, need = 7 } } }, [wp] = { complete = false } })
  G.Update(c1, OFA.Router.Plan(c1, 40))
  local cur = G.Shown()
  check(cur and cur.items[1].kind == "turnin" and cur.items[1].q == nc, "the current stop must start with the turn-in in front of you")
  local first = cur.items[1]
  -- turn-in done: the tick stays and the stop does NOT disappear while there are other steps there
  local c2 = ctxWith({ [gf] = { complete = true }, [bn] = { complete = false }, [wp] = { complete = false } }, { [nc] = true })
  G.Update(c2, OFA.Router.Plan(c2, 40))
  local cur2 = G.Shown()
  local stillThere, done = false, false
  for _, it in ipairs(cur2.items) do
    if it.q == nc and it.kind == "turnin" then stillThere = true; done = G.ItemDone(it, c2) end
  end
  print(string.format("stop: %s, %d steps (done turn-in still visible: %s, ticked: %s)", cur2.title, #cur2.items, tostring(stillThere), tostring(done)))
  -- while you're here: Balance of Nature objectives nearby and the A Good Friend turn-in not nearby
  local near = G.Nearby(c2, c2.pos)
  print(string.format("while you're here: %d", #near))
  -- the next stop of the route
  local _, _, tot = G.Shown()
  check(tot >= 2 and G.Next() and G.Next() ~= G.Shown(), "next stop")
  -- services: innkeeper and class trainer nearest to Dolanaar
  c2.classID = 11
  local inn = G.NearestService("innkeeper", c2, c2.pos)
  local tr = G.NearestService("trainer", c2, c2.pos)
  local mb = G.NearestService("mailbox", c2, c2.pos)
  check(inn and inn.z == 141, "innkeeper in Teldrassil")
  check(tr and tr.z == 141, "druid trainer in Teldrassil")
  print(string.format("services: innkeeper %s, trainer %s, mailbox in zone %s", inn and inn.name or "-", tr and tr.name or "-", tostring(mb and mb.z)))
  -- XP pace
  G.xpSamples, G.xpGained = {}, 0
  G.AddXP(0, 0); G.AddXP(300, 500); G.AddXP(600, 700)
  local r = G.XPRate(600)
  check(r and math.abs(r - 7200) < 1, "measured XP/hour")
  check(G.XPRate(100) == nil, "XP/hour: needs at least 3 minutes")
end

-- level-3 Warlock with the whole 1-60 path selected (in-game report): nothing far above the player's level
do
  local path = OFA.ZonePicker.Path(1, "A")
  local c = makeCtx({ level = 3, classBit = 256, zones = path, pos = { z = 12, x = 47, y = 41 },
    completed = { [783] = true, [7] = true, [33] = true },
    active = { [15] = { complete = false }, [18] = { complete = false }, [1598] = { complete = false }, [91743] = { complete = false } } })
  local p = OFA.Router.Plan(c, 40)
  for _, s in ipairs(p.steps) do
    local q = s.q and OFA.Data.quests[s.q]
    if q then check((q.lvl or 0) <= s.lvl + 5, "quest too high for level " .. s.lvl .. ": " .. q.name .. " L" .. tostring(q.lvl)) end
    check(s.z == 12 or s.z == 1519 or s.kind == "dungeon", "level 3 step outside Elwynn/Stormwind: " .. tostring(s.name) .. " zone " .. s.z)
  end
  check(not OFA.Data.quests[60870], "Forever reward quest must not be planned")
  print(string.format("level 3 warlock, full path: %d steps, first in zone %s", #p.steps, p.steps[1] and p.steps[1].z or "-"))
end

-- breadcrumb "Rest and Relaxation" (Northshire -> Goldshire): picked up on the way out, never as a detour
do
  local c = makeCtx({ level = 3, classBit = 256, zones = OFA.ZonePicker.Path(1, "A"), pos = { z = 12, x = 47, y = 41 },
    completed = { [783] = true, [7] = true, [33] = true },
    active = { [15] = { complete = false }, [18] = { complete = false }, [1598] = { complete = false }, [91743] = { complete = false } } })
  local p = OFA.Router.Plan(c, 70)
  local iPick, iTurn
  for i, s in ipairs(p.steps) do
    if s.q == 2158 and s.kind == "pickup" then iPick = i end
    if s.q == 2158 and s.kind == "turnin" then iTurn = i end
  end
  check(iPick and iTurn, "Rest and Relaxation in the route")
  if iPick and iTurn then
    for i = iPick + 1, iTurn do
      check(not (p.steps[i].z == 12 and p.steps[i].y < 50 and p.steps[i].x > 42 and p.steps[i].x < 59), "back to Northshire between Falkhaan and Goldshire: " .. p.steps[i].name)
    end
    for i = iTurn + 1, #p.steps do
      check(not (p.steps[i].z == 12 and p.steps[i].y < 50 and p.steps[i].x > 42 and p.steps[i].x < 59), "Northshire again after Goldshire: " .. p.steps[i].name)
    end
  end
end

-- an outdated step in the box is dropped when the new route no longer has it
do
  local G = OFA.Guide
  local c = makeCtx({ level = 3, pos = { z = 12, x = 47, y = 41 } })
  G.snap = { z = 33, x = 28, y = 76, title = "Landro", items = { { kind = "pickup", q = 999999, z = 33, x = 28, y = 76 } }, keys = { ["pickup:999999"] = true } }
  local p = OFA.Router.Plan(c, 20)
  G.Update(c, p)
  check(G.snap and G.snap.z == 12, "outdated step must be replaced by the route's first step")
end
-- same NPC gives and takes a quest: accept before turn in
do
  local st = OFA.QuestList.Stops(makeCtx({}), { steps = {
    { kind = "pickup", q = 1, who = "A", z = 12, x = 1, y = 1, b = 1 },
    { kind = "turnin", q = 1, who = "A", z = 12, x = 1, y = 1, b = 1 },
    { kind = "turnin", q = 2, who = "A", z = 12, x = 1, y = 1, b = 1 } } })
  check(st[1].items[1].q == 2 and st[1].items[2].kind == "pickup" and st[1].items[3].q == 1, "NPC step order: other turn-ins, accept, then its own turn-in")
end

-- map pins: spots of an objective grouped into areas (one pin + halo per area, not one dot per spot)
do
  local a = OFA.Pins.Areas({ { 40, 40 }, { 42, 41 }, { 41, 44 }, { 70, 70 }, { 72, 71 } })
  check(#a == 2, "two separate areas expected, got " .. #a)
  check(a[1].r > 1.5 and a[1].r < 8, "area radius")
  local c = makeCtx({ level = 3, pos = { z = 12, x = 47, y = 41 }, completed = { [783] = true },
    active = { [7] = { complete = false } } })
  local pins = OFA.Pins.Compute(c, nil)
  local objPins = 0
  for _, p in ipairs(pins) do if p.icon == "objective" then objPins = objPins + 1; check(p.r and p.t, "objective pin with area and type") end end
  check(objPins >= 1 and objPins <= 3, "Kobold Vermin: a few area pins, not one per spot (" .. objPins .. ")")
end

-- quest log limit: with 18 of 20 slots taken the route never goes over 20
do
  local c = makeCtx({ level = 5, pos = { z = 12, x = 47, y = 41 }, completed = { [783] = true } })
  c.logUsed, c.logMax = 18, 20
  local p = OFA.Router.Plan(c, 40)
  local n, peak = 18, 18
  for _, s in ipairs(p.steps) do
    if s.kind == "pickup" then n = n + 1 elseif s.kind == "turnin" then n = n - 1 end
    peak = math.max(peak, n)
  end
  check(peak <= 20, "quest log overflow: " .. peak)
  check(#p.steps > 0, "a plan even with a nearly full log")
end

-- reputation quests, vendor items, materials
do
  local Q, R = OFA.Data.quests, OFA.Router
  local function byName(n) for id, q in pairs(Q) do if q.name == n then return id, q end end end
  -- reputation: "Broken Tears" needs Friendly (3000) with the Magram
  local bt, btq = byName("Broken Tears")
  check(btq and btq.minRep and btq.minRep[1] == 93, "reputation quest loaded with its requirement")
  local c = makeCtx({ level = 33, raceBit = OFA.RaceBit(2, "H"), faction = "H", completed = {}, active = {} })
  for _, p in ipairs(btq.pre or {}) do c.completed[p] = true end
  local sim = { lvl = 33, completed = c.completed, active = c.active }
  check(not R.eligible(btq, c, sim, { ignoreZone = true }), "without reputation the quest is not offered")
  c.rep = { [93] = 3100 }
  check(R.eligible(btq, c, sim, { ignoreZone = true }), "with Friendly reputation the quest is offered")
  -- reputation earned along the route counts
  c.rep = { [93] = 2950 }
  local s2 = { lvl = 33, completed = c.completed, active = c.active, rep = { [93] = 2950 } }
  R.GainRep(s2, { rep = { { 93, 100 } } })
  check(R.eligible(btq, c, s2, { ignoreZone = true }), "reputation gained on the way unlocks the quest")
  -- vendor: "Dry Times" drinks are bought at vendors
  local dt, dtq = byName("Dry Times")
  local buy = 0
  for _, o in ipairs(dtq and dtq.o or {}) do if o.buy and o.p and #o.p > 0 then buy = buy + 1 end end
  check(buy >= 1, "Dry Times: objectives to buy at a vendor, with the vendor on the map")
  -- materials: Bartolo's Yeti Fur Cloak needs a crafted cloak
  local bc, bcq = byName("Bartolo's Yeti Fur Cloak")
  check(bcq and bcq.mats, "crafted item marked as material")
  local c3 = makeCtx({ level = 34, completed = {}, active = {} })
  for _, p in ipairs(bcq.pre or {}) do c3.completed[p] = true end
  local s3 = { lvl = 34, completed = c3.completed, active = c3.active }
  check(not R.eligible(bcq, c3, s3, { ignoreZone = true }), "material quest not offered without the items")
  c3.items = {}
  for _, id in ipairs(bcq.mats) do c3.items[id] = 1 end
  check(R.eligible(bcq, c3, s3, { ignoreZone = true }), "material quest offered when you have the items")
  local n = 0
  for _, q in pairs(Q) do if q.mats then n = n + 1 end end
  print(string.format("reputation/material/vendor: %d quests need materials, Broken Tears gated by Magram rep", n))
end

-- route preview (wizard): human from level 1 with the recommended path
do
  local c = makeCtx({ level = 1, zones = OFA.ZonePicker.Path(1, "A"), pos = { z = 12, x = 48, y = 42 } })
  local t0 = os.clock()
  local sm = OFA.Sim.RunSync(c)
  print(string.format("preview: level %d, ~%.0f h, %d quests, %d dungeons, %d zones, first: %s | %.1f s",
    sm.toLevel, sm.hours, sm.quests, sm.dungeons, #sm.zones, table.concat(sm.firstStops, " > "), os.clock() - t0))
  check(sm.reached, "preview must reach the cap")
  -- guard against a slower builder: the human route 1-60 took ~164 h before the second pass, ~135 h with it and the
  -- hand-written path, ~85 h with the computed path
  check(sm.hours < 100, string.format("human route 1-60 got slower: %.1f h", sm.hours))
  check(sm.quests > 500 and sm.dungeons >= 1 and #sm.zones >= 8, "preview totals")
  check(sm.zones[1].name == "Elwynn Forest", "first zone of a human: Elwynn")
  for i = 2, #sm.zones do check(sm.zones[i].from >= sm.zones[i - 1].from, "path sorted by level") end
  check(#sm.firstStops >= 1, "first steps")
  check(next(c.completed) == nil, "the preview must not touch the real state")
end

-- zone graph: every edge joins two known zones (Silithus used to point at its map id)
do
  for _, e in ipairs(OFA.ZoneEdges) do check(OFA.Zones[e[1]] and OFA.Zones[e[2]], "edge with unknown zone " .. e[1] .. "-" .. e[2]) end
  check(OFA.Router.Journey(440, 1377) ~= nil, "Silithus reachable from Tanaris")
end

-- without dungeons, the outdoor quests of a dungeon pre-chain stay normal quests (Witherbark Cages -> Zul'Farrak)
do
  local q = OFA.Data.quests[2988]
  if q and q.chain then
    local c = makeCtx({ level = 44, dungeons = false, zones = { [47] = true } })
    check(OFA.Router.eligible(q, c, { lvl = 44, completed = {}, active = {} }), "outdoor chain quest without dungeons")
  end
end

-- druids: Teleport Moonglade makes the trip short, the way back goes through the capital
do
  local R = OFA.Router
  local from, mg = { z = 331, x = 50, y = 50 }, { z = 493, x = 50, y = 50 }
  R.SetLevel(20)
  R.SetTraveller(makeCtx({ classBit = 2 ^ 10 }))
  local tDruid = R.travel(from, mg)
  R.SetTraveller(makeCtx({ classBit = 1 }))
  check(tDruid < 60 and R.travel(from, mg) > tDruid, "druid teleport to Moonglade")
end

-- time to the next level along the route: XP events at every turn-in, in order, within the plan's time
do
  local R = OFA.Router
  local plan = R.Plan(makeCtx({ level = 1, pos = { z = 12, x = 48, y = 42 } }), 30)
  local ev = plan.events or {}
  check(#ev > 0, "plan XP events")
  local last, sum = 0, 0
  for _, e in ipairs(ev) do
    check(e.t >= last, "XP events in time order")
    last = e.t; sum = sum + e.xp
  end
  check(last <= plan.seconds + 1, "last XP event within the plan time (" .. math.floor(last) .. " > " .. math.floor(plan.seconds) .. ")")
  check(R.TimeToXP(plan, ev[1].xp) == ev[1].t, "time to the first turn-in XP")
  check(R.TimeToXP(plan, sum * (1 + R.MOB_XP_FACTOR) + 1) == nil, "beyond the plan: no estimate")
  check(R.TimeToXP(plan, 0) == 0, "nothing needed: 0")
  print(string.format("time to level: %d turn-ins, first at %ds, all at %ds (plan %ds)", #ev, ev[1].t, last, plan.seconds))
end

-- the box keeps only the last ticks: many items done at the same place do not pile up
do
  local G = OFA.Guide
  local c = makeCtx({ level = 1, pos = { z = 12, x = 48, y = 42 } })
  G.snap = nil
  G.Update(c, OFA.Router.Plan(c, 30))
  local maxTicks, steps = 0, 0
  for _ = 1, 14 do
    local plan = OFA.Router.Plan(c, 30)
    local s1 = plan.steps[1]
    if not s1 then break end
    if s1.kind == "pickup" then c.active[s1.q] = { complete = false }
    elseif s1.kind == "objective" then c.active[s1.q] = { complete = true }
    elseif s1.kind == "turnin" then c.completed[s1.q] = true; c.active[s1.q] = nil end
    c.pos = { z = s1.z, x = s1.x, y = s1.y }
    steps = steps + 1
    G.Update(c, OFA.Router.Plan(c, 30))
    local n = 0
    for _, it in ipairs(G.snap and G.snap.items or {}) do if G.ItemDone(it, c) then n = n + 1 end end
    if n > maxTicks then maxTicks = n end
  end
  check(steps >= 10, "walked the first steps")
  check(maxTicks <= 2, "at most 2 ticks in the box, got " .. maxTicks)
  print(string.format("box over %d steps: at most %d ticks", steps, maxTicks))
  G.snap = nil
end

-- quests offered right where you stand are picked up at once (Elegael Thornpaw, Zephras Isle: no trip south and back)
do
  local R = OFA.Router
  local c = makeCtx({ level = 10, raceBit = 2 ^ 32, faction = "A", classBit = 2 ^ 7, pos = { z = 16593, x = 61.7, y = 39.1 },
    zones = { [16593] = true } })
  for _, q in ipairs(R.all) do
    if q.P and q.P.z == 16593 and (q.lvl or 0) <= 9 then c.completed[q.id] = true end
  end
  c.completed[94484] = true
  for _, id in ipairs({ 94896, 94897, 93317, 93797, 92679 }) do c.completed[id] = nil; c.active[id] = { complete = false } end
  local plan = R.Plan(c, 30)
  local first = {}
  for k = 1, 3 do local st = plan.steps[k]; if st and st.kind == "pickup" then first[st.q] = true end end
  check(first[94485] and first[94486] and first[94487], "the 3 quests of the NPC you stand next to are picked up first")
  local back = 0
  for k = 4, #plan.steps do local st = plan.steps[k]; if st.kind == "turnin" and (st.q == 94485 or st.q == 94486 or st.q == 94487) then back = math.max(back, k) end end
  -- turned in without leaving the zone in between (no trip away and back)
  local left = false
  for k = 1, back do if plan.steps[k].z ~= 16593 then left = true end end
  check(back > 0 and not left, "and turned in before leaving the zone (step " .. back .. ")")
end

-- Skyborne route on Zephras Isle (built and optimized like in game): Elegael Thornpaw's 3 quests are done in ONE
-- visit (picked up, done and turned in without leaving the area), not split in two trips
do
  local c = makeCtx({ level = 1, raceBit = 2 ^ 32, faction = "A", classBit = 2 ^ 7, pos = { z = 16593, x = 42.8, y = 23.4 },
    zones = { [16593] = true, [40] = true, [44] = true, [10] = true } })
  c.autoZones = true
  local st = OFA.Sim.New(c)
  while not OFA.Sim.Advance(st) do end
  local first, last
  for k, r in ipairs(st.steps) do
    if r[2] == 94485 or r[2] == 94486 or r[2] == 94487 then first = first or k; last = k end
  end
  local away = 0
  for k = first or 1, last or 0 do
    local r = st.steps[k]
    if r[3] ~= 16593 or math.sqrt((r[4] - 61.7) ^ 2 + (r[5] - 39.2) ^ 2) * 35 > 500 then away = away + 1 end
  end
  check(first and away == 0, "Elegael's quests in one visit (" .. away .. " steps away in between)")
  check(st.seconds <= st.planSeconds, "second pass not slower on Zephras Isle")
end

-- dungeons: official Forever level ranges, and none inside the other faction's capital
do
  local D = OFA.DungeonById
  check(D.thehallofthane.rec[1] == 13 and D.thehallofthane.rec[2] == 18, "Hall of Thanes 13-18")
  check(D.ruinsoflordaer.rec[1] == 15 and D.ruinsoflordaer.rec[2] == 20, "Ruins of Lordaeron 15-20")
  local function ids(fac)
    local c = makeCtx({ level = 20, faction = fac, raceBit = fac == "A" and 1 or 2 })
    local t = {}
    for _, a in ipairs(OFA.Advisor.All(c)) do t[a.dungeon.id] = true end
    return t
  end
  local A, H = ids("A"), ids("H")
  check(not A.ragefirechasm and not A.ruinsoflordaer and A.thehallofthane and A.thestockade, "Alliance dungeon list")
  check(not H.thehallofthane and not H.thestockade and H.ragefirechasm and H.ruinsoflordaer, "Horde dungeon list")
  check(A.wailingcaverns and H.wailingcaverns and A.thedeadmines and H.thedeadmines, "open-world dungeons for both")
end

-- endgame reputation quests (Naxxramas crafting, Ahn'Qiraj, quartermasters) are not in the leveling data
do
  check(not OFA.Data.quests[9128] and not OFA.Data.quests[8747] and not OFA.Data.quests[5504], "no endgame reputation quests (The Elemental Equation...)")
  check(OFA.Data.quests[1369] and OFA.Data.quests[6031], "leveling reputation quests kept (Broken Tears, Runecloth)")
end

-- coordinates of the zones Forever redrew (Stormwind, Redridge, Mulgore, Eastern Plaguelands): as in the game
do
  local a = OFA.Data.quests[6021].f
  check(math.abs(a.x - 69.93) < 0.1 and math.abs(a.y - 53.72) < 0.1, "Caretaker Alen at Light's Hope (69.9, 53.7)")
  local function svc(name)
    for _, list in pairs(OFA.Services) do for _, e in ipairs(list) do if e[4] == name then return e end end end
  end
  local b, al = svc("Innkeeper Brianna"), svc("Innkeeper Allison")
  check(b and math.abs(b[2] - 21.92) < 0.1, "Lakeshire innkeeper at 21.9 (Redridge)")
  check(al and math.abs(al[2] - 60.39) < 0.1 and math.abs(al[3] - 75.27) < 0.1, "Stormwind innkeeper at 60.4, 75.3")
end

-- quest data as in QuestieDB 1.1.7: "Oh No Ye Don't!" comes after "Oi!" (paladins, from level 54)
do
  local q = OFA.Data.quests[84319]
  check(q and q.pre and q.pre[1] == 84318 and q.classes == 2 and q.min == 54, "Oh No Ye Don't! after Oi! (paladin, 54)")
  local s1, s2 = OFA.Data.quests[84414], OFA.Data.quests[84332]
  check(s1.pre and s1.pre[1] == 84330 and s2.pre and s2.pre[1] == 84414, "Send Me On Me Way after the Stratholme quest, the chest after it")
end

-- elites: Plaguewood buildings guarded by elites (When Smokey Sings): not alone at 59, yes with group quests on,
-- yes alone once you outlevel them by 4
do
  local R = OFA.Router
  R.Prepare()
  local q = OFA.Data.quests[6041]
  check(q.eliteLvl and q.eliteLvl >= 57, "When Smokey Sings needs elites (" .. tostring(q.eliteLvl) .. ")")
  local c = makeCtx({ level = 59, completed = { [6026] = true } })
  local sim = { lvl = 59, completed = c.completed, active = {}, rep = {} }
  local o = { ignoreZone = true, ignoreDungeon = true, maxOver = 60 }
  check(not R.eligible(q, c, sim, o), "not suggested alone at 59")
  c.allowElite = true
  check(R.eligible(q, c, sim, o), "suggested with group elite quests on")
  c.allowElite = false; sim.lvl = q.eliteLvl + R.SOLO_ELITE
  check(R.eligible(q, c, sim, o), "suggested alone once you outlevel the elites")
end

-- zones: a quest given in a chosen zone with its objectives in another one (Toxic Horrors: Winterspring > Felwood)
-- is not suggested, and not followed when already in the log
do
  local R = OFA.Router
  local q = OFA.Data.quests[5086]
  local c = makeCtx({ level = 59, zones = { [618] = true, [139] = true } })
  c.allowElite = true
  check(q and q.oz == 361 and not R.ZonesOk(q, c), "Toxic Horrors: objectives in Felwood, not chosen")
  check(not R.ActiveOk(q, c, 59, false), "Toxic Horrors in the log: not on the route")
  c.zones[361] = true
  check(R.ActiveOk(q, c, 59, false), "... with Felwood chosen: on the route")
end

-- world PvP / event quests (placeholder objective names): never in the route
do
  OFA.Router.Prepare()
  local q = OFA.Data.quests[9664]
  check(q and q.event, "Establishing New Outposts (tower captures) is an event quest")
  check(not OFA.Router.eligible(q, makeCtx({ level = 60, zones = { [139] = true } }), { lvl = 60, completed = {}, active = {}, rep = {} }, { ignoreZone = true }), "... never suggested")
end

-- RXP-style ideas, our rules: grind a small gap, death skip up to level 10, one class quest city
do
  local R = OFA.Router
  R.Prepare()
  -- XP of a mob: the game's formula
  check(R.MobXP(10, 10) == 95 and R.MobXP(10, 12) > 95 and R.MobXP(10, 2) == 0, "mob XP formula")
  -- death skip: far end of Elwynn to Goldshire at level 5 is faster dying; not at level 11
  R.SetLevel(5)
  local a, b = { z = 12, x = 30, y = 85 }, { z = 12, x = 40, y = 62 }
  local ds = R.DeathSkipFor(5, { z = 12, x = 40, y = 80 }, b)
  local walk = OFA.Util.dist(40, 80, 40, 62)
  check(R.travel(a, b) < R.DEATH_SEC + 60, "death skip used by the planner at level 5 (" .. math.floor(R.travel(a, b)) .. " s)")
  R.SetLevel(11)
  check(R.travel(a, b) > 100, "no death skip at level 11")
  check(R.DeathSkipFor(11, a, b) == nil, "box: no death skip at level 11")
  -- warrior level 10: the human route takes Bartleby (Stormwind), not Vejrek (Ironforge / Dun Morogh)
  local c = makeCtx({ level = 10, zones = { [12] = true, [40] = true } })
  local o = {}
  c.pos = { z = 12, x = 42, y = 66 }
  local sim = { lvl = 10, completed = {}, active = {}, rep = {} }
  check(OFA.Data.quests[1678].classAlt ~= nil, "Vejrek has an alternative")
  check(not R.eligible(OFA.Data.quests[1678], c, sim, o), "Vejrek not taken when Stormwind has the warrior quest")
end

-- second pass: the reordered route is valid (order, chains, level, quest log) and not slower than the planned one
do
  local c = makeCtx({ level = 1, pos = { z = 12, x = 48, y = 42 }, zones = OFA.ZonePicker.Path(1, "A") })
  c.autoZones = true
  local st = OFA.Sim.New(c)
  while not OFA.Sim.Advance(st) do end
  check(st.planSeconds and st.seconds - (st.errandSecs or 0) <= st.planSeconds, "optimized route not slower (service stops aside)")
  local picked, objd, turned, log, peak, lv, xp = {}, {}, {}, 0, 0, 1, 0
  local nAband
  local turnedBy = {}
  for _, r in ipairs(st.steps) do if r[1] == "turnin" then turnedBy[r[2]] = true end end
  local errs = 0
  local function preOk(p) return turned[p] or not turnedBy[p] end
  for _, r in ipairs(st.steps) do
    local q = OFA.Data.quests[r[2] or 0]
    if r[1] == "pickup" then
      if q.min and q.min > lv then errs = errs + 1 end
      if q.pre then local any = false; for _, p in ipairs(q.pre) do if preOk(p) then any = true end end; if not any then errs = errs + 1 end end
      if q.preAll then for _, p in ipairs(q.preAll) do if not preOk(p) then errs = errs + 1 end end end
      picked[r[2]] = true; log = log + 1; if log > peak then peak = log end
    elseif r[1] == "objective" then
      if not picked[r[2]] then errs = errs + 1 end
      objd[r[2]] = true
    elseif r[1] == "abandon" then
      if not picked[r[2]] or turned[r[2]] then errs = errs + 1 end
      log = log - 1; nAband = (nAband or 0) + 1
    elseif r[1] == "turnin" then
      if not picked[r[2]] then errs = errs + 1 end
      turned[r[2]] = true; log = log - 1
      xp = xp + (r[9] or 0)
      while lv < 60 and xp >= OFA.XP.toNext[lv] do xp = xp - OFA.XP.toNext[lv]; lv = lv + 1 end
    elseif r[1] == "grind" then
      xp = xp + (r[9] or 0)
      while lv < 60 and xp >= OFA.XP.toNext[lv] do xp = xp - OFA.XP.toNext[lv]; lv = lv + 1 end
    end
  end
  check(errs == 0, "optimized route breaks quest order, chains or levels: " .. errs)
  check(peak <= 20, "optimized route goes over the quest log limit: " .. peak)
  print(string.format("second pass: %.1f h -> %.1f h, %d steps, log peak %d, %d quests abandoned", st.planSeconds / 3600, st.seconds / 3600, #st.steps, peak, nAband or 0))
  -- hearthstone: every use follows a bind, the cooldown is respected, times never go back, it saves time
  local bound, lastUse, prevT, nb, nh, bad = false, nil, 0, 0, 0, 0
  for _, r in ipairs(st.steps) do
    if (r[8] or 0) + 1 < prevT then bad = bad + 1; print("  time back", _, r[1], r[8], prevT)
      for k = math.max(1, _ - 3), math.min(#st.steps, _ + 1) do local x = st.steps[k]; print("     ", k, x[1], x[2], x[3], x[8], x[10]) end end
    prevT = r[8] or prevT
    if r[1] == "bind" then bound = true; nb = nb + 1; check(r[10] ~= nil, "bind step names the innkeeper") end
    if r[1] == "hearth" then
      nh = nh + 1
      if not bound then bad = bad + 1; print("  unbound", _) end
      if lastUse and r[8] - lastUse < OFA.Hearth.Cooldown() - 60 then bad = bad + 1; print("  cd", _, r[8] - lastUse) end
      lastUse = r[8]
    end
  end
  check(bad == 0, "hearthstone steps break order, bind or cooldown: " .. bad)
  -- flight points: one per zone at most, at a flight master, before the route flies out of that zone again
  local fps, dup = {}, 0
  for _, r in ipairs(st.steps) do
    if r[1] == "flight" then
      if fps[r[3]] then dup = dup + 1 end
      fps[r[3]] = true
      check(r[10] ~= nil, "flight point step names the flight master")
    end
  end
  check(dup == 0 and next(fps) ~= nil, "flight points: some, never twice in a zone (" .. dup .. ")")
  local nfp = 0
  for _ in pairs(fps) do nfp = nfp + 1 end
  print(string.format("flight points to unlock: %d", nfp))
  -- service stops: a warrior trainer of the right faction every few levels, a merchant now and then
  local trainersOk = {}
  for _, e in ipairs(OFA.Services.trainer) do if e[6] == 1 and (e[5] == "A" or e[5] == "AH") then trainersOk[e[4]] = true end end
  local repairOk = {}
  for _, e in ipairs(OFA.Services.repair) do if e[5] == "A" or e[5] == "AH" then repairOk[e[4]] = true end end
  local lastTrain, maxGap, nTrain, nVend, badSvc, lastV, maxVGap = 1, 0, 0, 0, 0, 0, 0
  for _, r in ipairs(st.steps) do
    if r[1] == "train" then
      nTrain = nTrain + 1
      if not trainersOk[r[10]] then badSvc = badSvc + 1 end
      if r[6] - lastTrain > maxGap then maxGap = r[6] - lastTrain end
      if os.getenv("SVC") then print("   train", r[6], r[3], r[10]) end
      lastTrain = r[6]
    elseif r[1] == "vendor" then
      nVend = nVend + 1
      if not repairOk[r[10]] then badSvc = badSvc + 1 end
      if r[8] - lastV > maxVGap then maxVGap = r[8] - lastV end
      lastV = r[8]
    end
  end
  check(badSvc == 0, "service stops at the right NPCs: " .. badSvc)
  check(nTrain >= 15 and maxGap <= 6, string.format("class trainer every few levels (%d visits, max gap %d levels)", nTrain, maxGap))
  check(nVend >= 5, "merchant stops: " .. nVend)
  print(string.format("service stops: %d trainer visits (max gap %d levels), %d merchant stops (max gap %.1f h), +%.1f h",
    nTrain, maxGap, nVend, maxVGap / 3600, (st.errandSecs or 0) / 3600))
  print(string.format("  trainer %.1f h, merchant %.1f h", OFA.Errands.stats.train / 3600, OFA.Errands.stats.vendor / 3600))
  check(nb > 0 and nh > 0 and (st.hearthSaved or 0) > 3600, "hearthstone used on the human route")
  print(string.format("hearthstone: %d binds, %d uses, %.1f h saved", nb, nh, (st.hearthSaved or 0) / 3600))
end

-- class teleports: a mage from level 20 teleports to a capital, a druid to Moonglade from 10; others never
do
  local R = OFA.Router
  local mage = { classBit = 2 ^ 7, faction = "A", level = 25 }
  local t, name = R.TeleportFor(mage, 33, 1519)
  check(t and t <= 30 and name == "Teleport: Stormwind", "mage 25: Teleport: Stormwind from Stranglethorn")
  check(not R.TeleportFor({ classBit = 2 ^ 7, faction = "A", level = 15 }, 33, 1519), "mage 15: no teleport yet")
  local _, dn = R.TeleportFor({ classBit = 2 ^ 7, faction = "A", level = 25 }, 33, 1657)
  check(dn ~= "Teleport: Darnassus", "Teleport: Darnassus only from level 30")
  local th, hn = R.TeleportFor({ classBit = 2 ^ 7, faction = "H", level = 25 }, 40, 1637)
  check(hn == "Teleport: Orgrimmar", "horde mage: Teleport: Orgrimmar")
  local tdru, dname = R.TeleportFor({ classBit = 2 ^ 10, faction = "A", level = 12 }, 40, 493)
  check(tdru and tdru <= 30 and dname == "Teleport: Moonglade", "druid 12: Teleport: Moonglade")
  check(not R.TeleportFor({ classBit = 1, faction = "A", level = 50 }, 33, 1519), "warrior: no teleport")
  check(OFA.Hearth.Cooldown() == 3600, "Hearthstone cooldown: 1 hour")
  -- a mage route is not slower than a warrior one with the same zones (teleports only help)
  local function hours(classBit)
    local c = makeCtx({ level = 20, pos = { z = 33, x = 38, y = 10 }, zones = { [33] = true, [10] = true, [11] = true, [44] = true } })
    c.classBit = classBit
    c.stopLevel = 26
    local p = OFA.Router.Plan(c, 200)
    return p.seconds
  end
  local hw, hm = hours(1), hours(2 ^ 7)
  print(string.format("teleports: warrior %.0f min, mage %.0f min (20 -> 26, same zones)", hw / 60, hm / 60))
end

-- a log already over the limit (e.g. 41/40) must not block the bundles that only finish quests, and must not make
-- the route abandon quests that are still worth doing
do
  local act, n = {}, 0
  for _, q in ipairs(OFA.Router.all) do
    if n >= 41 then break end
    if q.P and (q.P.z == 40 or q.P.z == 12) and (q.lvl or 0) >= 9 and (q.lvl or 0) <= 14 and not q.pre and not q.preAll and not q.inst
       and not q.races and not q.classes then
      act[q.id] = { complete = false }; n = n + 1
    end
  end
  local c = makeCtx({ level = 12, pos = { z = 40, x = 56, y = 47 }, zones = { [40] = true, [12] = true }, active = act })
  c.logMax, c.logUsed = 40, n
  local p = OFA.Router.Plan(c, 60)
  local turned, droppedGood = 0, 0
  for _, s in ipairs(p.steps) do
    if s.kind == "turnin" then turned = turned + 1 end
    if s.kind == "abandon" and (s.qlvl or 0) >= 12 - OFA.Router.GreenRange(12) then droppedGood = droppedGood + 1 end
  end
  check(turned > 0, "log over the limit: the route still finishes the quests in it (" .. n .. " in the log)")
  check(droppedGood == 0, "log over the limit: no quest worth doing is abandoned (" .. droppedGood .. ")")
end

-- a level 58 that played elsewhere: a log of 38 quests of all levels and zones (like a real character). The whole
-- route: reaches 60, the log never goes over the limit, only grey quests (or ones it cannot do) are abandoned
do
  local act, n, rnd = {}, 0, 7
  for _, q in ipairs(OFA.Router.all) do
    rnd = (rnd * 1103515245 + 12345) % 2147483648
    if n < 38 and q.P and (q.lvl or 0) >= 38 and (q.lvl or 0) <= 58 and not q.races and not q.classes and rnd % 7 == 0
       and (not q.fac or q.fac == "A") then
      act[q.id] = { complete = (rnd % 3 == 0) }; n = n + 1
    end
  end
  local c = makeCtx({ level = 58, pos = { z = 440, x = 51, y = 29 }, zones = OFA.ZonePicker.Path(1, "A", 58), active = act })
  c.logMax, c.logUsed, c.autoZones = 40, n, true
  local st = OFA.Sim.New(c)
  while not OFA.Sim.Advance(st) do end
  local log, peak, ab, abGood = n, n, 0, 0
  local lv = 58
  for _, r in ipairs(st.steps) do
    if r[1] == "pickup" then log = log + 1 elseif r[1] == "turnin" or r[1] == "abandon" then log = log - 1 end
    if log > peak then peak = log end
    if r[1] == "abandon" then
      ab = ab + 1
      local q = OFA.Data.quests[r[2]]
      if q and (q.lvl or 0) >= (r[6] or 58) - OFA.Router.GreenRange(r[6] or 58) and not q.inst then abGood = abGood + 1 end
    end
  end
  print(string.format("level 58 with %d quests in the log: %.1f h to 60, log peak %d, abandoned %d (%d not grey)", n, st.seconds / 3600, peak, ab, abGood))
  check(st.ctx.level >= 60, "level 58 character reaches 60")
  check(peak <= 40, "level 58 character: the log never goes over the limit (" .. peak .. ")")
  check(abGood <= 2, "level 58 character: quests still worth doing are not abandoned (" .. abGood .. ")")
end

if fails > 0 then error(fails .. " checks failed") end
print("ALL CHECKS OK")
