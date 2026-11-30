#!/usr/bin/env python3
"""Quests that need you to beat elite mobs: an elite to kill (objective), or objectives in an area full of elites
(e.g. Plaguewood, Stromgarde, Jintha'Alor). Writes Data/Elite.lua: OFA.Data.eliteLvl[quest] = level of those elites.
The route takes them only with "group elite quests" on, or once you outlevel the elites (solo).
Usage: python3 tools/make_elite.py   (needs tools/cache from tools/export_forever.py)"""
import os, re, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import extract as E

RADIUS = 2.5          # map units around each objective spot
MIN_ELITES, SHARE = 4, 0.4
GUARD = 1.0           # an elite this close to an objective spot guards it (a building with its protector)
GUARDED = 0.5         # ... at half of the spots or more: the quest goes through elites
OFF_LEVEL = 6         # elites much higher than the quest are something else (a patrol, a dungeon gate)


def quests():
    out = {}
    d = os.path.join(HERE, "..", "Data")
    for fn in os.listdir(d):
        if fn.startswith("Quests_") or fn == "Extra.lua":
            for line in open(os.path.join(d, fn), encoding="utf-8"):
                m = re.match(r"^Q\[(\d+)\]=", line)
                if not m:
                    continue
                oz = re.search(r",oz=(\d+)", line)
                pts = [(float(a), float(b)) for a, b in re.findall(r"\{(-?[\d.]+),(-?[\d.]+)\}", line.split(",s={")[0])]
                inst = re.search(r"[{,]inst=\"", line) is not None
                ids = [int(i) for i in re.findall(r"id=(\d+),name=\"[^\"]*\",p=", line)]
                out[int(m.group(1))] = (int(oz.group(1)) if oz else None, pts, inst, ",elite=true" in line, ids,
                                        int((re.search(r"[{,]lvl=(\d+)", line) or [0, "0"])[1]))
    return out


def main():
    db = E.Db()
    hostile = {}                     # zone -> [(x, y, elite, level)]
    for i, n in db.npc.items():
        if E.g(n, 13):               # friendly to a faction: not a mob
            continue
        rank = E.g(n, 6) or 0
        lvl = E.g(n, 5) or E.g(n, 4) or 0
        if lvl <= 1:
            continue
        for z, pts in db.spawn_zones("npc", i).items():
            for x, y in pts:
                hostile.setdefault(z, []).append((x, y, rank == 1, lvl))
    res = {}
    for qid, (oz, pts, inst, elite, ids, qlvl) in sorted(quests().items()):
        if inst or not oz or not pts:
            continue
        lv = []
        if elite:                    # the objective itself is an elite
            for i in ids:
                n = db.npc.get(i)
                if n and (E.g(n, 6) or 0) in (1, 2, 3):
                    lv.append(E.g(n, 5) or qlvl)
        near_e, near_n, el, guarded = 0, 0, [], set()
        for x, y, e, l in hostile.get(oz, []):
            if e and l > qlvl + OFF_LEVEL:
                continue
            if any(abs(x - a) <= RADIUS and abs(y - b) <= RADIUS for a, b in pts):
                near_n += 1
                if e:
                    near_e += 1
                    el.append(l)
                    for k, (a, b) in enumerate(pts):
                        if abs(x - a) <= GUARD and abs(y - b) <= GUARD:
                            guarded.add(k)
        if el and len(guarded) >= 3 and len(guarded) >= GUARDED * len(pts):
            el.sort()
            lv.append(el[len(el) // 2])
        if lv:
            res[qid] = max(lv)
    body = E.HEADER.replace("tools/extract.py", "tools/make_elite.py")
    body += "-- quest -> level of the elites you have to beat (objective or area full of elites)\n"
    body += "OFA.Data = OFA.Data or {}\nOFA.Data.eliteLvl = " + E.lua(res) + "\n"
    E.write(os.path.join(HERE, "..", "Data", "Elite.lua"), body)
    print("quests with elites: %d" % len(res))


if __name__ == "__main__":
    main()
