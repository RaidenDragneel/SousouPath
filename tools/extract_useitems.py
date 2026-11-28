#!/usr/bin/env python3
"""
SousouPath - quest items to USE (Data/UseItems.lua) from the QuestieDB Forever cache (tools/cache, GPL-3.0).

For every quest in Data/Quests_*.lua: the item the quest gives you (sourceItemId, field 11) and the items it needs
in your bags (requiredSourceItems, field 21). In game the box shows a button only for the ones that really have a
"Use:" effect (GetItemSpell), so letters and plain quest items never get one.

    python3 tools/extract_useitems.py
"""
import glob
import os
import re

from extract import HEADER, load, lua, write

HERE = os.path.dirname(os.path.abspath(__file__))
DATA = os.path.normpath(os.path.join(HERE, "..", "Data"))


def main():
    ours = set()
    for path in glob.glob(os.path.join(DATA, "Quests_*.lua")):
        ours.update(int(m) for m in re.findall(r"^Q\[(\d+)\]=", open(path, encoding="utf-8").read(), re.M))
    quests = load("quest")
    out = {}
    for qid in sorted(ours):
        rec = quests.get(qid)
        if not isinstance(rec, list):
            continue
        items = []
        src = rec[10] if len(rec) > 10 else None
        if isinstance(src, int) and src > 0:
            items.append(src)
        req = rec[20] if len(rec) > 20 else None
        if isinstance(req, list):
            items.extend(i for i in req if isinstance(i, int) and i > 0 and i not in items)
        if items:
            out[qid] = items
    write(os.path.join(DATA, "UseItems.lua"), HEADER +
          "-- Items a quest gives you or needs in your bags; the box offers a button only for those with a Use: effect.\n"
          "OFA.Data = OFA.Data or {}\nOFA.Data.useItems = " + lua(out) + "\n")
    print("quests with items:", len(out))


if __name__ == "__main__":
    main()
