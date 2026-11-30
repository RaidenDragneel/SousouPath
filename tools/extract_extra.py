#!/usr/bin/env python3
"""
SousouPath - extra data (Data/Extra.lua), added on top of the quest files:
  1. quests that need a REPUTATION (left out by extract.py): with the reputation required (min / max)
  2. where to get the ITEMS of objectives that have no place on the map: vendors (with position)
     or "materials" (crafting, auction house, random drops: nothing to plan unless you already have them)

Input: tools/cache (python3 -I tools/baked_to_cache.py <QuestieDB-x.y.z-Forever.zip>). The quest files in Data/ are
not touched: only quests that are not there yet are added.
    python3 tools/extract_extra.py
"""
import glob
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import extract as E  # noqa: E402

DATA = os.path.normpath(os.path.join(HERE, "..", "Data"))
MAX_VENDORS = 6
QUEST_ITEM_CLASS = 12


def current_quests():
    """{id: {noloc: [item ids of objectives without a place], inst}} read by running the quest files in Lua."""
    from lupa.lua51 import LuaRuntime
    lua = LuaRuntime(unpack_returned_tuples=True)
    lua.execute("OFA = {}")
    run = lua.eval("function(src) assert(loadstring(src))('SousouPath', OFA) end")
    for path in sorted(glob.glob(os.path.join(DATA, "Quests_*.lua"))):
        run(open(path, encoding="utf-8").read())
    out = {}
    for qid, q in lua.eval("OFA.Data.quests").items():
        noloc = []
        if q["o"]:
            for o in q["o"].values():
                if o["t"] == "item" and not o["p"] and not o["c"] and o["id"]:
                    noloc.append(int(o["id"]))
        out[int(qid)] = {"noloc": noloc, "inst": bool(q["inst"])}
    return out


def vendors(db, item_id, near_zone):
    pts = []
    for v in E.g(db.item.get(item_id), 14) or []:
        name = db.name("npc", v)
        for z, ps in db.spawn_zones("npc", v).items():
            if z in E.SUPPORTED and ps:
                x, y = ps[0]
                pts.append((0 if z == near_zone else 1, z, E.r2(x), E.r2(y), name))
    pts.sort(key=lambda p: (p[0], p[1]))
    seen, out = set(), []
    for _, z, x, y, n in pts:
        if (z, n) in seen:
            continue
        seen.add((z, n))
        out.append([z, x, y, n])
        if len(out) >= MAX_VENDORS:
            break
    return out


def main():
    db = E.Db()
    cur = current_quests()

    # 1) reputation quests: build them as if the requirement was not there, then add it back
    rep = {}
    for qid, q in db.quest.items():
        mn, mx = E.g(q, 19), E.g(q, 20)
        if (mn or mx) and qid not in cur:
            rep[qid] = (mn, mx)
            while len(q) < 20:
                q.append(None)
            q[18], q[19] = None, None
    records = E.build(db)
    added = []
    for qid, (mn, mx) in sorted(rep.items()):
        if qid in records:
            rec, home = records[qid]
            # level 60 reputation quests are endgame (Argent Dawn Naxxramas crafting, Cenarion Circle / Brood of
            # Nozdormu for Ahn'Qiraj, quartermasters): not leveling, and their NPCs may not be in the world yet
            if (rec.get("lvl") or 0) >= 60:
                continue
            if isinstance(mn, list) and len(mn) >= 2:
                rec["minRep"] = [mn[0], mn[1]]
            if isinstance(mx, list) and len(mx) >= 2:
                rec["maxRep"] = [mx[0], mx[1]]
            added.append((qid, rec))

    # 2) items of objectives without a place: vendors or "materials"
    src = {}
    items = {}
    for qid, info in cur.items():
        if info["inst"]:
            continue
        for it in info["noloc"]:
            items.setdefault(it, qid)
    for rec_id, rec in added:
        for o in rec.get("o", []):
            if o.get("t") == "item" and not o.get("p") and not o.get("c") and not rec.get("inst"):
                items.setdefault(o.get("id"), rec_id)
    nv = nm = 0
    for it, qid in sorted(items.items()):
        if it is None:
            continue
        q = db.quest.get(qid)
        giver = E.endpoint(db, E.g(q, 2)) if q else None
        v = vendors(db, it, giver and giver.get("z"))
        if v:
            src[it] = {"v": v}
            nv += 1
        elif E.g(db.item.get(it), 12) != QUEST_ITEM_CLASS:
            # crafted / auction house / fishing / random drop: not something the route can plan
            src[it] = {"m": True}
            nm += 1
        # quest items with no source: obtained through the quest itself (used object, gossip...): left as they are

    body = E.HEADER.replace("tools/extract.py", "tools/extract_extra.py")
    body += "OFA.Data = OFA.Data or {}\nOFA.Data.quests = OFA.Data.quests or {}\nlocal Q = OFA.Data.quests\n"
    body += "-- quests that need a reputation (minRep / maxRep = {faction, value})\n"
    body += "".join("Q[%d]=%s\n" % (qid, E.lua(rec)) for qid, rec in added)
    body += "-- where to get items with no place on the map: v = vendors {zone, x, y, name}, m = materials (craft / AH / random drop)\n"
    body += "OFA.Data.itemSrc = " + E.lua(src) + "\n"
    E.write(os.path.join(DATA, "Extra.lua"), body)
    print("reputation quests added: %d | items: %d sold by vendors, %d materials" % (len(added), nv, nm))


if __name__ == "__main__":
    main()
