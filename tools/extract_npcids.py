#!/usr/bin/env python3
"""NPC ids for the NPC names the addon shows (quest givers, turn-ins, service NPCs, item sources), so that on a
non-English client the names can be read from the game in its language (Core/Names.lua). Writes Data/NpcIds.lua.

    python3 tools/extract_npcids.py        (input: tools/cache, from tools/baked_to_cache.py)
"""
import glob, os, re, sys
from lupa.lua51 import LuaRuntime
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from extract import Db, g, HEADER, lua, write  # noqa: E402
ROOT = os.path.normpath(os.path.join(HERE, ".."))
L = LuaRuntime(unpack_returned_tuples=True)
L.execute("OFA = {}")
ld = L.eval("function(p) local f = assert(loadfile(p)); f('SousouPath', OFA) end")
for f in sorted(glob.glob(os.path.join(ROOT, "Data", "Quests_*.lua"))) + [os.path.join(ROOT, "Data", "Services.lua"), os.path.join(ROOT, "Data", "ItemStarts.lua")]:
    ld(f)
O = L.globals().OFA
names = set()
for _, q in O.Data.quests.items():
    for k in ("s", "f"):
        e = q[k]
        if e and e["n"]:
            names.add(e["n"])
for _, lst in O.Services.items():
    if not hasattr(lst, "values"): continue
    for e in lst.values():
        if e and e[4] and isinstance(e[4], str): names.add(e[4])
for _, e in O.ItemStarts.items():
    if e["k"] == "npc": names.add(e["n"])
db = Db()
byname = {}
for nid, row in db.npc.items():
    n = g(row, 1)
    if n in names and n not in byname:
        byname[n] = nid
lines = [HEADER.rstrip("\n"), "-- NPC ids by (English) name, for the names in the client's language: Core/Names.lua", "OFA.NpcIds = {"]
for n in sorted(byname):
    lines.append("  [%s] = %d," % (lua(n), byname[n]))
lines.append("}")
write(os.path.join(ROOT, "Data", "NpcIds.lua"), "\n".join(lines) + "\n")
print("NPC names: %d, with an id: %d" % (len(names), len(byname)))
