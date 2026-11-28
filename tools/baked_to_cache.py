#!/usr/bin/env python3
"""
Rebuilds tools/cache (the input of tools/extract.py) from the QuestieDB-x.y.z-Forever.zip package alone:
the package carries the full compiled Forever database ("baked" in the TOC: quests, NPCs, objects, items)
and the support files (dungeons, quest XP). No code from the package is run.

    python3 -I tools/baked_to_cache.py /path/to/QuestieDB-1.1.3-Forever.zip
    python3 tools/extract.py
"""
import os
import sys
import tempfile
import zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import questie_baked as QB  # noqa: E402

CACHE = os.path.join(HERE, "cache")
KINDS = {"Quest-": "foreverQuest.txt", "Npc-": "foreverNpc.txt", "Object-": "foreverObject.txt", "Item-": "foreverItem.txt"}
SUPPORT = (("support/Forever/Zones/dungeons.lua", "dungeons.lua"),
           ("support/Forever/QuestXP/xpDB-classic.lua", "xp-classic.lua"),
           ("support/Forever/QuestXP/xpDB-traces.lua", "xp-traces.lua"))


def lua(v):
    if v is None:
        return "nil"
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, int):
        return str(v)
    if isinstance(v, float):
        return repr(v)
    if isinstance(v, bytes):
        v = v.decode("utf-8", "replace")
    if isinstance(v, str):
        return '"' + v.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n").replace("\r", "") + '"'
    if isinstance(v, list):
        return "{" + ",".join(lua(x) for x in v) + "}"
    if isinstance(v, dict):
        ints = [k for k in v if isinstance(k, int) and k >= 1]
        if len(ints) == len(v) and ints and max(ints) <= 2 * len(ints) + 8:
            # small integer keys: positional, like the official generator (Lua sees no difference)
            return "{" + ",".join(lua(v.get(k)) for k in range(1, max(ints) + 1)) + "}"
        return "{" + ",".join("[%s]=%s" % (lua(k), lua(x)) for k, x in v.items()) + "}"
    return "nil"


def entity(b, prefix, i):
    """Positional row: field N = index N (like the official generator's output)."""
    row = b.row(prefix, i) or {}
    fields = {}
    if isinstance(row, list):                      # only the first fields, stored as an array
        row = {k + 1: v for k, v in enumerate(row)}
    mask = row.get(b"p") or row.get("p")
    for k, v in row.items():
        if isinstance(k, int) and v is not None:
            fields[k] = v
    if mask is None:
        # no presence mask: look for table fields one by one
        for f in range(1, 41):
            if f not in fields:
                v = b.field(prefix, i, f)
                if v is not None:
                    fields[f] = v
    else:
        f = 1
        while mask:
            if mask & 1:
                v = b.field(prefix, i, f)
                if v is not None:
                    fields[f] = v
            mask >>= 1
            f += 1
    n = max(fields) if fields else 0
    return "{" + ",".join(lua(fields.get(k)) for k in range(1, n + 1)) + "}"


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    os.makedirs(CACHE, exist_ok=True)
    with zipfile.ZipFile(sys.argv[1]) as z, tempfile.TemporaryDirectory() as tmp:
        toc = [n for n in z.namelist() if n.endswith("_Forever.toc")][0]
        z.extract(toc, tmp)
        b = QB.Baked(os.path.join(tmp, toc))
        for prefix, name in KINDS.items():
            ids = sorted(b.ids(prefix))
            with open(os.path.join(CACHE, name), "w", encoding="utf-8") as out:
                for i in ids:
                    out.write("[%d] = %s,\n" % (i, entity(b, prefix, i)))
            print("%-8s %d" % (prefix[:-1], len(ids)))
        for src, dst in SUPPORT:
            name = [n for n in z.namelist() if n.endswith(src)][0]
            with z.open(name) as f, open(os.path.join(CACHE, dst), "wb") as o:
                o.write(f.read())
    print("cache ready:", CACHE)


if __name__ == "__main__":
    main()
