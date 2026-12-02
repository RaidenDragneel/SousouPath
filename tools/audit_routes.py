#!/usr/bin/env python3
"""Route audit: builds the whole 1-60 route of a race/class (recommended zones) and lists what looks pointless:
BOUNCE (a short visit to a zone between two stays in the same one), HOP (a short stay on the other continent),
OUTSIDE (zones not chosen, capitals aside), LEG (15+ minutes on the move). For checking changes to the planner.
Usage: python3 tools/audit_routes.py RACE FACTION CLASS   e.g. 1 A 1 (human warrior); a few minutes each."""
import re, sys, os, glob
from lupa.lua51 import LuaRuntime
ROOT=os.path.abspath(os.path.join(os.path.dirname(__file__), '..'))
L=LuaRuntime(unpack_returned_tuples=True); g=L.globals(); g.ROOT=ROOT
g.DATA_FILES=L.table_from(sorted(os.path.basename(p) for p in glob.glob(ROOT+'/Data/Quests_*.lua')))
src=open(ROOT+'/tests/journey.lua').read(); i=src.index('local results = {}')
L.execute(src[:i]+r'''
for _, f in ipairs({ "Core/Simulate.lua", "Core/RouteOpt.lua", "Core/FlightPoints.lua", "Core/Errands.lua", "Core/Hearth.lua" }) do assert(loadfile(ROOT .. "/" .. f))("SousouPath", OFA) end
function ROUTE(race, fac, class, stop)
  OFA.simRace = race
  local start = OFA.RaceStart[race] or 16593
  local c = { level=1, xp=0, completed={}, active={}, ignored={}, ignoredDungeons={}, profile=OFA.Profiles.route, dungeons=true,
    raceBit=OFA.RaceBit(race, fac), classBit=2^(class-1), faction=fac, allowElite=false, xpOverride={}, autoZones=true,
    known={[start]=true}, zones=OFA.ZonePicker.Path(race, fac), stopLevel=stop }
  local st = OFA.Sim.New(c)
  while not OFA.Sim.Advance(st) do end
  local k = {}
  local zones, lastZ, lvlAt = {}, nil, {}
  for _, r in ipairs(st.steps) do
    k[r[1]] = (k[r[1]] or 0) + 1
    if r[1] ~= "flight" and r[3] ~= lastZ then lastZ = r[3]; zones[#zones+1] = (OFA.Zones[r[3]] and OFA.Zones[r[3]].name or r[3]) .. "@" .. (r[6] or 0) end
    if r[6] and not lvlAt[r[6]] then lvlAt[r[6]] = r[8] end
  end
  local t = {}
  for kk, v in pairs(k) do t[#t+1] = kk .. "=" .. v end
  table.sort(t)
  local lv = {}
  for l = 2, (stop or 20) do if lvlAt[l] then lv[#lv+1] = l .. ":" .. math.floor(lvlAt[l] / 60) .. "m" end end
  return table.concat(t, " "), st.seconds, table.concat(zones, " > "), table.concat(lv, " ")
end
function QINFO(id) local q = OFA.Data.quests[id]; if not q then return nil end
  return q.name, q.lvl, q.P and OFA.Zones[q.P.z] and OFA.Zones[q.P.z].name or "?", q.min end
function WHY(id, race, fac, class, doneList)
  local q = OFA.Data.quests[id]; if not q then return "not in our data" end
  OFA.simRace = race
  local done = {}
  for _, d in ipairs(doneList) do done[d] = true end
  local lvl = math.max(q.lvl or 1, q.min or 1)
  local ctx = { level=lvl, completed=done, active={}, ignored={}, ignoredDungeons={}, profile=OFA.Profiles.route, dungeons=true,
    raceBit=OFA.RaceBit(race, fac), classBit=2^(class-1), faction=fac, allowElite=false, zones={} }
  local sim = { lvl=lvl, completed=done, active={}, rep={} }
  if OFA.Router.eligible(q, ctx, sim, { ignoreZone=true, ignoreDungeon=true, maxOver=60 }) then return "eligible" end
  local t = {}
  for _, k in ipairs({"races","classes","fac","inst","chain","minRep","mats","maxl","repeatable","event","prof","elite","hidden"}) do
    if q[k] ~= nil then t[#t+1] = k .. "=" .. tostring(type(q[k]) == "table" and "{..}" or q[k]) end
  end
  if q.pre then local m = {} for _, p in ipairs(q.pre) do if not done[p] then m[#m+1] = p end end; t[#t+1] = "pre missing " .. table.concat(m, ",") end
  if q.preAll then local m = {} for _, p in ipairs(q.preAll) do if not done[p] then m[#m+1] = p end end; if #m > 0 then t[#t+1] = "preAll missing " .. table.concat(m, ",") end end
  if not q.P then t[#t+1] = "no pickup point" end
  return "filtered: " .. table.concat(t, " ")
end
function ELIG(id, race, fac, class, lvl)
  local q = OFA.Data.quests[id]; if not q then return "not in our data" end
  OFA.simRace = race
  local ctx = { level=lvl, completed={}, active={}, ignored={}, ignoredDungeons={}, profile=OFA.Profiles.route, dungeons=true,
    raceBit=OFA.RaceBit(race, fac), classBit=2^(class-1), faction=fac, allowElite=false, zones={} }
  local sim = { lvl=lvl, completed={}, active={}, rep={} }
  local ok = OFA.Router.eligible(q, ctx, sim, { ignoreZone=true, ignoreDungeon=true, maxOver=60 })
  return ok and "eligible" or "filtered"
end

function AUDIT(race, fac, cls, stop)
  OFA.simRace = race
  local start = OFA.RaceStart[race]
  local zones = OFA.ZonePicker.Path(race, fac)
  local c = { level=1, xp=0, completed={}, active={}, ignored={}, ignoredDungeons={}, profile=OFA.Profiles.route, dungeons=true,
    raceBit=OFA.RaceBit(race, fac), classBit=2^(cls-1), classID=cls, faction=fac, allowElite=false, xpOverride={}, autoZones=true,
    known={[start]=true}, zones=zones, stopLevel=stop }
  local st = OFA.Sim.New(c)
  while not OFA.Sim.Advance(st) do end
  local Z = OFA.Zones
  local function zn(z) return (Z[z] and Z[z].name) or tostring(z) end
  local segs = {}
  for i, r in ipairs(st.steps) do
    if r[1] ~= "flight" and r[1] ~= "hearth" then
      local sg = segs[#segs]
      if sg and sg.z == r[3] then sg.t2 = r[8]; sg.n = sg.n + 1; sg.l2 = r[6]
      else segs[#segs+1] = { z = r[3], t1 = r[8], t2 = r[8], n = 1, l1 = r[6], l2 = r[6], kinds = {} } end
      local k = segs[#segs].kinds; k[r[1]] = (k[r[1]] or 0) + 1
    end
  end
  local out = {}
  local function add(s) out[#out+1] = s end
  add(string.format("TOTAL %.1f h, %d steps, %d zone segments", st.seconds/3600, #st.steps, #segs))
  -- A: short visit to a zone between two stays in the same zone
  for i = 2, #segs - 1 do
    local a, b, c2 = segs[i-1], segs[i], segs[i+1]
    if a.z == c2.z and (b.t2 - b.t1) < 900 then
      local ks = {}
      for k, v in pairs(b.kinds) do ks[#ks+1] = k .. v end
      add(string.format("BOUNCE L%d %s > %s (%d min, %d steps: %s) > back", b.l1, zn(a.z), zn(b.z), math.floor((b.t2-b.t1)/60), b.n, table.concat(ks, " ")))
    end
  end
  -- B: short stay on the other continent
  local cs = {}
  for _, sg in ipairs(segs) do
    local cont = Z[sg.z] and Z[sg.z].cont or "?"
    local c3 = cs[#cs]
    if c3 and c3.c == cont then c3.t2 = sg.t2; c3.l2 = sg.l2; c3.zs[#c3.zs+1] = zn(sg.z)
    else cs[#cs+1] = { c = cont, t1 = sg.t1, t2 = sg.t2, l1 = sg.l1, l2 = sg.l2, zs = { zn(sg.z) } } end
  end
  for i = 2, #cs - 1 do
    if cs[i-1].c == cs[i+1].c and cs[i].t2 - cs[i].t1 < 2700 and cs[i].c ~= "?" then
      add(string.format("HOP L%d-%d to %s for %d min (%s)", cs[i].l1, cs[i].l2, cs[i].c, math.floor((cs[i].t2-cs[i].t1)/60), table.concat(cs[i].zs, ",")))
    end
  end
  -- C: zones outside the chosen ones (not capitals)
  local seen = {}
  for _, sg in ipairs(segs) do
    if not zones[sg.z] and not (Z[sg.z] and Z[sg.z].hub) and not seen[sg.z] then
      seen[sg.z] = true
      local ks = {}
      for k, v in pairs(sg.kinds) do ks[#ks+1] = k .. v end
      add(string.format("OUTSIDE L%d %s (%s)", sg.l1, zn(sg.z), table.concat(ks, " ")))
    end
  end
  -- D: long legs on foot
  local prev
  for i, r in ipairs(st.steps) do
    if prev and r[1] ~= "flight" and r[1] ~= "hearth" and prev[1] ~= "hearth" and r[8] - prev[8] > 900 and r[1] ~= "dungeon" and r[1] ~= "grind" then
      add(string.format("LEG L%d %d min: %s %s > %s %s", r[6], math.floor((r[8]-prev[8])/60), prev[1], zn(prev[3]), r[1], zn(r[3])))
    end
    prev = r
  end
  return table.concat(out, string.char(10))
end
''')

import sys
race, fac, cls = int(sys.argv[1]), sys.argv[2], int(sys.argv[3])
print(g.AUDIT(race, fac, cls, 60))
