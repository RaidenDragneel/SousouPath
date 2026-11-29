#!/usr/bin/env python3
"""Performance check with the simulated WoW API: how long each recurring job takes and how much garbage it makes.
A realistic character: level 30 human, ~700 quests done, 20 in the log, a whole saved route.
WoW runs the same Lua 5.1 interpreter (no JIT): the times are a fair estimate, the ratios are what matters."""
import os, sys
from lupa.lua51 import LuaRuntime

root = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
lua = LuaRuntime(unpack_returned_tuples=True)
lua.execute(open(os.path.join(root, "tests", "wow_stub.lua"), encoding="utf-8").read())
g = lua.globals()
lua.execute("OFA_NS = {}")
files = [l.strip().replace("\\", "/") for l in open(os.path.join(root, "SousouPath.toc"), encoding="utf-8")
         if l.strip() and not l.startswith("#")]
loader = lua.eval("function(path, ns) local fn = assert(loadfile(path)); fn('SousouPath', ns) end")
for f in files:
    loader(os.path.join(root, f), g.OFA_NS)

print(lua.execute(r"""
FIRE('ADDON_LOADED', 'SousouPath'); FIRE('PLAYER_LOGIN')
local OFA = SousouPath
if SousouPathWizard then SousouPathWizard:Hide() end
SousouPathDB.wizardDone = true
SousouPathDB.arrow = true; SousouPathDB.shown = true
-- a level 30 human in the Wetlands: quests up to level 24 of the Alliance zones done, 20 in the log
STATE.level = 30; STATE.mapID = 1437; STATE.x = 0.10; STATE.y = 0.60
local done, log = {}, {}
for id, q in pairs(OFA.Data.quests) do
  local Z = q.P and OFA.Zones[q.P.z]
  if Z and (Z.faction == 'A' or Z.faction == 'B') and (q.lvl or 99) <= 24 then done[id] = true end
end
local objs = {}
for id, q in pairs(OFA.Data.quests) do
  if #log < 20 and not done[id] and q.lvl and q.lvl >= 26 and q.lvl <= 32 and q.P and OFA.Zones[q.P.z] and OFA.Zones[q.P.z].faction ~= 'H' and not q.races and not q.classes then
    log[#log + 1] = { questID = id, title = q.name, isHeader = false, done = false }
    objs[id] = { { text = 'Thing slain: 3/10', type = 'monster', finished = false, numFulfilled = 3, numRequired = 10 } }
  end
end
STATE.completed, STATE.log, STATE.objectives = done, log, objs
SousouPathDB.zones = OFA.ZonePicker.Path(1, 'A', 30)
local n = 0 for _ in pairs(done) do n = n + 1 end
local out = { string.format('character: level 30, %d quests done, %d in the log', n, #log) }

local function ms(f, reps)
  local t0 = os.clock()
  for i = 1, reps do f(i) end
  return (os.clock() - t0) * 1000 / reps
end
local function garbage(f, reps)
  collectgarbage('collect'); collectgarbage('stop')
  local k0 = collectgarbage('count')
  for i = 1, reps do f(i) end
  local k = (collectgarbage('count') - k0) / reps
  collectgarbage('restart')
  return k
end

-- the route build (in game: one plan per frame, then the second pass in 8 ms slices)
debugprofilestop = function() return os.clock() * 1000 end
local phase = {}
local function wrap(tbl, name, label)
  local f = tbl[name]
  tbl[name] = function(...)
    local t0 = os.clock()
    local a, b, c = f(...)
    local dt = (os.clock() - t0) * 1000
    local p = phase[label] or { n = 0, total = 0, worst = 0 }
    phase[label] = p
    p.n, p.total = p.n + 1, p.total + dt
    if dt > p.worst then p.worst = dt end
    return a, b, c
  end
end
wrap(OFA.RouteOpt, 'Steps', 'second pass apply')
wrap(OFA.FlightPoints, 'Apply', 'flight points pass')
wrap(OFA.Hearth, 'Apply', 'hearthstone pass')
SousouPathCharDB.route = nil; OFA.Route.building = nil
OFA.Route.Rebuild('perf')
local frames, worst, total, over16 = 0, 0, 0, 0
while OFA.Route.building do
  local t0 = os.clock()
  OFA.Route.Step()
  local dt = (os.clock() - t0) * 1000
  frames, total = frames + 1, total + dt
  if dt > worst then worst = dt end
  if dt > 16 then over16 = over16 + 1 end
end
local route = OFA.Route.Get()
out[#out + 1] = string.format('route build: %d frames, %.0f ms in all, worst frame %.1f ms (%d frames over 16 ms), route %d steps', frames, total, worst, over16, #route.steps)
for label, p in pairs(phase) do
  out[#out + 1] = string.format('   %-22s x%-4d total %6.0f ms  worst %6.1f ms', label, p.n, p.total, p.worst)
end

OFA.Recompute()
out[#out + 1] = string.format('BuildContext:          %6.2f ms', ms(function() OFA.BuildContext() end, 30))
out[#out + 1] = string.format('Recompute (full):      %6.2f ms', ms(function() OFA.Recompute() end, 20))
out[#out + 1] = string.format('Route.View:            %6.2f ms', ms(function() OFA.Route.View(OFA.ctx) end, 50))
out[#out + 1] = string.format('LightRefresh (log upd):%6.2f ms', ms(function() OFA.LightRefresh() end, 200))
out[#out + 1] = string.format('Box refresh (1/s):     %6.2f ms   garbage %.1f KB', ms(function() OFA.UI.Refresh() end, 200),
  garbage(function() OFA.UI.Refresh() end, 100))
out[#out + 1] = string.format('Bags check (bag upd.):  %6.3f ms', ms(function() OFA.ReadMaterials() end, 200))
out[#out + 1] = string.format('Reputation read:       %6.3f ms', ms(function() OFA.ReadReputation() end, 200))
out[#out + 1] = string.format('Markers update (1/s):  %6.3f ms', ms(function() OFA.Marks.Update() end, 500))
-- arrow on an area with many spots, 30 times a second
local spots = {}
for i = 1, 300 do spots[i] = { 10 + (i % 30) * 2, 50 + math.floor(i / 30) * 2 } end
OFA.Arrow.SetGoal({ z = 11, x = 10, y = 50, text = 'Kill', spots = spots })
out[#out + 1] = string.format('Arrow tick (30/s):     %6.3f ms   garbage %.2f KB', ms(function(i) STATE.x = 0.10 + (i % 50) / 5000; OFA.Arrow.Tick() end, 3000),
  garbage(function() OFA.Arrow.Tick() end, 300))
OFA.Arrow.SetGoal({ z = 148, x = 36, y = 45, text = 'Far' })
out[#out + 1] = string.format('Arrow tick, other zone:%6.3f ms', ms(function() OFA.Arrow.Tick() end, 3000))
out[#out + 1] = string.format('Map pins refresh:      %6.2f ms', ms(function() if OFA.MapPins and OFA.MapPins.Refresh then OFA.MapPins.Refresh() end end, 50))
collectgarbage('collect')
out[#out + 1] = string.format('addon memory after GC: %.0f KB (Lua state, data included)', collectgarbage('count'))
local function size(t, seen)
  seen = seen or {}
  if type(t) ~= 'table' or seen[t] then return 0 end
  seen[t] = true
  local n = 40
  for k, v in pairs(t) do n = n + 16 + size(k, seen) + size(v, seen) + (type(v) == 'string' and #v or 0) end
  return n
end
out[#out + 1] = string.format('saved route: ~%.0f KB per character', size(SousouPathCharDB.route) / 1024)
return table.concat(out, '\n')
"""))
