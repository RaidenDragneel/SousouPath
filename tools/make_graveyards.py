#!/usr/bin/env python3
"""Spirit healers (graveyards) by zone, from the NPC database: Data/Graveyards.lua.
OFA.Graveyards[zone] = { {x, y}, ... }. Used for the death skip (die and come back at the graveyard, up to level 10).
Usage: python3 tools/make_graveyards.py   (needs tools/cache from tools/export_forever.py)"""
import os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import extract as E


def main():
    db = E.Db()
    gy = {}
    for i, n in db.npc.items():
        if E.g(n, 1) != "Spirit Healer":
            continue
        for z, pts in db.spawn_zones("npc", i).items():
            for x, y in pts:
                if not any(abs(x - a) < 1 and abs(y - b) < 1 for a, b in gy.get(z, [])):
                    gy.setdefault(z, []).append([round(x, 2), round(y, 2)])
    for z in gy:
        gy[z].sort()
    body = E.HEADER.replace("tools/extract.py", "tools/make_graveyards.py")
    body += "-- zone -> graveyards (spirit healers) { x, y }\nOFA.Graveyards = " + E.lua(gy) + "\n"
    E.write(os.path.join(HERE, "..", "Data", "Graveyards.lua"), body)
    print("graveyards: %d in %d zones" % (sum(len(v) for v in gy.values()), len(gy)))


if __name__ == "__main__":
    main()
