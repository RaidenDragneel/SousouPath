#!/usr/bin/env python3
"""Recommended paths computed by the route builder (not written by hand).

For each race (and faction, for races that can pick one) the whole 1-60 route is built with every zone of the
faction it can use (other races' starting zones left out). The zones the route really uses (MIN_STEPS steps or
more) become the recommended path, in the order the route reaches them. The path is then built again with only
those zones, to check it is as fast. Writes Data/Paths.lua.

Usage: python3 tools/make_paths.py   (from the addon folder; a few minutes)
"""
import glob
import os
import sys

from lupa.lua51 import LuaRuntime

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
MIN_STEPS = 20
# race, faction, class used for the route (class quests are added for every class anyway), name
SPECS = [
    (1, "A", 1, "Human"), (3, "A", 1, "Dwarf"), (7, "A", 1, "Gnome"), (4, "A", 1, "Night Elf"),
    (2, "H", 1, "Orc"), (8, "H", 1, "Troll"), (6, "H", 1, "Tauren"), (5, "H", 1, "Undead"),
    (95, "A", 8, "Skyborne"), (95, "H", 8, "Skyborne"),
]

L = LuaRuntime(unpack_returned_tuples=True)
g = L.globals()
g.ROOT = ROOT
g.DATA_FILES = L.table_from(sorted(os.path.basename(p) for p in glob.glob(os.path.join(ROOT, "Data/Quests_*.lua"))))
src = open(os.path.join(ROOT, "tests/journey.lua")).read()
L.execute(src[:src.index("local results = {}")] + r'''
for _, f in ipairs({ "Core/Simulate.lua", "Core/RouteOpt.lua", "Core/FlightPoints.lua", "Core/Hearth.lua" }) do
  assert(loadfile(ROOT .. "/" .. f))("SousouPath", OFA)
end
function BUILD(race, faction, class, zones)
  OFA.simRace = race
  local start = OFA.RaceStart[race]
  if not start then for z, Z in pairs(OFA.Zones) do if Z.race == race then start = z end end end
  local c = { level = 1, xp = 0, completed = {}, active = {}, ignored = {}, ignoredDungeons = {}, profile = OFA.Profiles.route,
    dungeons = true, raceBit = OFA.RaceBit(race, faction), classBit = 2 ^ (class - 1), faction = faction, allowElite = false,
    xpOverride = {}, autoZones = true, known = { [start] = true }, zones = zones }
  local st = OFA.Sim.New(c)
  while not OFA.Sim.Advance(st) do end
  return st
end
function ZNAME(z) return OFA.Zones[z] and OFA.Zones[z].name or tostring(z) end
function CANDIDATES(race, faction)
  OFA.simRace = race
  local own = {}
  if OFA.RaceStart[race] then own[OFA.RaceStart[race]] = true end
  local set = {}
  for _, z in ipairs(OFA.ZoneList(faction)) do
    if own[z.area] or not OFA.ZonePicker.START_OF[z.area] then set[z.area] = true end
  end
  for z, Z in pairs(OFA.Zones) do if Z.race == race then set[z] = true end end
  return set
end
function USED(st, minSteps)
  local count, first = {}, {}
  for k, r in ipairs(st.steps) do
    local Z = OFA.Zones[r[3]]
    if Z and not Z.hub and r[1] ~= "bind" and r[1] ~= "hearth" then
      count[r[3]] = (count[r[3]] or 0) + 1
      first[r[3]] = first[r[3]] or k
    end
  end
  local list = {}
  for z, n in pairs(count) do if n >= minSteps then list[#list + 1] = z end end
  table.sort(list, function(a, b) return first[a] < first[b] end)
  local set = {}
  for _, z in ipairs(list) do set[z] = true end
  return list, set
end
''')

out = {}
rows = []
for race, fac, cls, name in SPECS:
    allz = g.CANDIDATES(race, fac)
    st = g.BUILD(race, fac, cls, allz)
    lst, sset = g.USED(st, MIN_STEPS)
    path = [int(lst[i]) for i in range(1, len(lst) + 1)]
    st2 = g.BUILD(race, fac, cls, sset)
    rows.append((name, fac, st.seconds / 3600, st2.seconds / 3600, len(path)))
    out.setdefault(race, {})[fac] = path
    print("%-10s %s  all zones %.1f h -> path (%d zones) %.1f h" % (name, fac, st.seconds / 3600, len(path), st2.seconds / 3600))
    sys.stdout.flush()

lines = ["local ADDON, OFA = ...",
         "-- Recommended paths, computed by tools/make_paths.py with the route builder: the zones a whole 1-60 route",
         "-- really uses when it may pick any zone of the faction, in the order it reaches them. Do not edit by hand.",
         "OFA.RecommendedPaths = {"]
for race in sorted(out):
    parts = []
    for fac in sorted(out[race]):
        names = ", ".join(g.ZNAME(z) for z in out[race][fac])
        parts.append("    %s = { %s },   -- %s" % (fac, ", ".join(str(z) for z in out[race][fac]), names))
    lines.append("  [%d] = {\n%s\n  }," % (race, "\n".join(parts)))
lines.append("}")
open(os.path.join(ROOT, "Data/Paths.lua"), "w").write("\n".join(lines) + "\n")
print("wrote Data/Paths.lua")
