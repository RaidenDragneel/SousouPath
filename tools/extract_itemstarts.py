#!/usr/bin/env python3
"""Quests started by an item (a drop: "Elmpaw's Head", "Furlbrow's Deed"...): where you get the item.

The quest database has no NPC to talk to for them, only the item. The item comes from a few named creatures or
objects: their spawn is where the route "picks up" the quest (kill the creature / open the object, loot the item,
use it). Items that drop from many creature types (a random drop) are left out: the route cannot count on them.
Writes Data/ItemStarts.lua.

    python3 tools/extract_itemstarts.py        (input: tools/cache, from tools/baked_to_cache.py)
"""
import glob
import os
import sys

from lupa.lua51 import LuaRuntime

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from extract import Db, g, r2, SUPPORTED, HEADER, lua, write  # noqa: E402

MAX_SOURCES = 2      # creature / object types the item comes from
MAX_SPAWNS = 8       # with 2 sources: their spawns in all (a few objects)

ROOT = os.path.normpath(os.path.join(HERE, ".."))
L = LuaRuntime(unpack_returned_tuples=True)
L.execute("OFA = {}")
ld = L.eval("function(p) local f = assert(loadfile(p)); f('SousouPath', OFA) end")
for f in sorted(glob.glob(os.path.join(ROOT, "Data", "Quests_*.lua"))):
    ld(f)
quests = L.globals().OFA.Data.quests

db = Db()
out, skipped = {}, 0
for qid, q in quests.items():
    s = q["s"]
    if not s or s["x"] or not s["item"]:
        continue
    item = s["item"]
    it = db.item.get(item)
    if not it:
        skipped += 1
        continue
    sources = [("npc", n) for n in (g(it, 2) or [])] + [("obj", o) for o in (g(it, 3) or [])]
    best, bestN, spawns, rare = None, 0, 0, False
    for kind, i in sources:
        rank = g(db.npc.get(i), 6) or 0 if kind == "npc" else 0
        if rank in (2, 4):
            rare = True                      # a rare: not always there, the route cannot count on it
        zs = db.spawn_zones(kind, i)
        for z, pts in zs.items():
            spawns += len(pts)
            if z in SUPPORTED and len(pts) > bestN:          # the zone where it is found the most
                x = sum(p[0] for p in pts) / len(pts)
                y = sum(p[1] for p in pts) / len(pts)
                best, bestN = {"n": db.name(kind, i), "k": kind, "z": z, "x": r2(x), "y": r2(y)}, len(pts)
                if rank in (1, 3):
                    best["elite"] = True             # an elite or a boss: a group, like the elite quests
    # one named creature (also a rare that walks around: many spawn points), or up to 2 sources with few spawns
    if not best or rare or len(sources) > MAX_SOURCES or (len(sources) > 1 and spawns > MAX_SPAWNS):
        skipped += 1
        continue
    best["item"] = g(it, 1) or ("item " + str(item))
    out[int(qid)] = best

lines = [HEADER.rstrip("\n"),
         "-- quests started by an item: { [quest] = { n = creature/object, k = npc|obj, z, x, y, item = item name } }",
         "OFA.ItemStarts = {"]
for qid in sorted(out):
    lines.append("  [%d] = %s," % (qid, lua(out[qid])))
lines.append("}")
write(os.path.join(ROOT, "Data", "ItemStarts.lua"), "\n".join(lines) + "\n")
print("item-started quests: %d with a known source, %d left out (random drop or unknown)" % (len(out), skipped))
