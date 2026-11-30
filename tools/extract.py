#!/usr/bin/env python3
"""
SousouPath - data generator (Data/*.lua) from the QuestieDB FOREVER database.

    python3 tools/export_forever.py /path/to/QuestieDB     # once: creates tools/cache/forever*.txt
    python3 tools/extract.py                                # generates Data/*.lua and updates the .toc

Source: https://github.com/Questie/QuestieDB (GPL-3.0), "Forever" flavor: base + Era corrections +
Forever delta + traces, applied by the official generator. The generated data is a derivative of it
(see NOTICE.md).
"""
import math
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
CACHE = os.path.join(HERE, "cache")
FILES = {"quest": "foreverQuest.txt", "npc": "foreverNpc.txt", "object": "foreverObject.txt", "item": "foreverItem.txt"}

# race masks: bits 2^32 / 2^33 are the Forever "Skyborne" flags (Alliance / Horde)
ALLIANCE_MASK = 1 + 4 + 8 + 64 + 2 ** 32
HORDE_MASK = 2 + 16 + 32 + 128 + 2 ** 33
MAX_LEVEL = 60                      # quests above this level are excluded

# negative zoneOrSort categories that are kept: class quests and a few others. The other negative ones are
# events (Winter Veil, Darkmoon, Lunar Festival...), seasonal, professions, invasions, reputations, etc.
KEEP_NEG_SORTS = {-61, -81, -82, -141, -161, -162, -261, -262, -263, -676}

# zones: area (AreaTable), ui (Classic Era uiMapID, confirmed by MiyaLevel data), levels, faction A/H/B.
# Levels are MiyaLevel's indicative ones. yd (width in yards) is NOT here: it is read from the game.
KALIMDOR = {616, 16593, 141, 14, 215, 148, 17, 406, 331, 400, 405, 15, 357, 440, 16, 361, 490, 618, 1377, 1657, 1637, 1638, 493}
Z = lambda area, key, name, ui, lo, hi, fac, **kw: dict(area=area, key=key, name=name, ui=ui, min=lo, max=hi, faction=fac,
                                                         cont="K" if area in KALIMDOR else "E", **kw)
ZONES = [
    Z(12, "Elwynn", "Elwynn Forest", 1429, 1, 10, "A", extra_sort=[9]),
    Z(1, "DunMorogh", "Dun Morogh", 1426, 1, 10, "A", extra_sort=[132]),
    Z(141, "Teldrassil", "Teldrassil", 1438, 1, 10, "A", extra_sort=[188]),
    Z(14, "Durotar", "Durotar", 1411, 1, 10, "H", extra_sort=[363]),
    Z(215, "Mulgore", "Mulgore", 1412, 1, 10, "H", extra_sort=[220]),
    Z(85, "Tirisfal", "Tirisfal Glades", 1420, 1, 10, "H", extra_sort=[154]),
    Z(40, "Westfall", "Westfall", 1436, 10, 18, "A"),
    Z(38, "LochModan", "Loch Modan", 1432, 10, 18, "A"),
    Z(148, "Darkshore", "Darkshore", 1439, 10, 20, "A"),
    Z(17, "Barrens", "The Barrens", 1413, 10, 25, "H"),
    Z(130, "Silverpine", "Silverpine Forest", 1421, 10, 20, "H"),
    Z(44, "Redridge", "Redridge Mountains", 1433, 16, 25, "A"),
    Z(10, "Duskwood", "Duskwood", 1431, 20, 30, "A"),
    Z(11, "Wetlands", "Wetlands", 1437, 20, 30, "A"),
    Z(406, "Stonetalon", "Stonetalon Mountains", 1442, 15, 28, "B"),
    Z(331, "Ashenvale", "Ashenvale", 1440, 18, 30, "B"),
    Z(267, "Hillsbrad", "Hillsbrad Foothills", 1424, 20, 32, "B"),
    Z(400, "ThousandNeedles", "Thousand Needles", 1441, 25, 35, "B"),
    Z(36, "Alterac", "Alterac Mountains", 1416, 30, 40, "B"),
    Z(45, "Arathi", "Arathi Highlands", 1417, 30, 40, "B"),
    Z(33, "Stranglethorn", "Stranglethorn Vale", 1434, 30, 45, "B"),
    Z(405, "Desolace", "Desolace", 1443, 30, 40, "B"),
    Z(15, "Dustwallow", "Dustwallow Marsh", 1445, 35, 45, "B"),
    Z(3, "Badlands", "Badlands", 1418, 35, 45, "B"),
    Z(8, "Swamp", "Swamp of Sorrows", 1435, 35, 45, "B"),
    Z(51, "SearingGorge", "Searing Gorge", 1427, 43, 50, "B"),
    Z(47, "Hinterlands", "The Hinterlands", 1425, 40, 50, "B"),
    Z(357, "Feralas", "Feralas", 1444, 40, 50, "B"),
    Z(440, "Tanaris", "Tanaris", 1446, 40, 50, "B"),
    Z(16, "Azshara", "Azshara", 1447, 45, 55, "B"),
    Z(4, "BlastedLands", "Blasted Lands", 1419, 45, 55, "B"),
    Z(361, "Felwood", "Felwood", 1448, 48, 55, "B"),
    Z(490, "UnGoro", "Un'Goro Crater", 1449, 48, 55, "B"),
    Z(46, "BurningSteppes", "Burning Steppes", 1428, 50, 58, "B"),
    Z(28, "WPL", "Western Plaguelands", 1422, 50, 58, "B"),
    Z(618, "Winterspring", "Winterspring", 1452, 55, 60, "B"),
    Z(139, "EPL", "Eastern Plaguelands", 1423, 55, 60, "B"),
    Z(1377, "Silithus", "Silithus", 1451, 55, 60, "B"),
    # Forever: starting island of the Skyborne (race 95), both factions; offered only to Skyborne characters
    Z(16593, "ZephrasIsle", "Zephras Isle", 2521, 1, 12, "B", race=95),
    # Forever: new leveling zones
    Z(16591, "Riverglades", "Riverglades", 2548, 36, 44, "B"),
    Z(616, "MountHyjal", "Mount Hyjal", 2482, 55, 60, "B"),
    # cities / hubs: not selectable; their quests show up only if class, chain or if you are there
    Z(1519, "Stormwind", "Stormwind City", 1453, 1, 60, "A", hub=True),
    Z(1537, "Ironforge", "Ironforge", 1455, 1, 60, "A", hub=True),
    Z(1657, "Darnassus", "Darnassus", 1457, 1, 60, "A", hub=True),
    Z(1637, "Orgrimmar", "Orgrimmar", 1454, 1, 60, "H", hub=True),
    Z(1638, "ThunderBluff", "Thunder Bluff", 1456, 1, 60, "H", hub=True),
    Z(1497, "Undercity", "Undercity", 1458, 1, 60, "H", hub=True),
    Z(493, "Moonglade", "Moonglade", 1450, 1, 60, "B", hub=True),
]

# travel between zones, in seconds (estimates, TUNABLE): roads, boats, zeppelins, tram
EDGES = [
    # Eastern Kingdoms, north (Horde)
    (85, 130, 520), (85, 28, 560), (85, 1497, 200), (130, 267, 600), (267, 36, 420), (267, 45, 600), (36, 45, 480),
    (28, 139, 520), (45, 11, 560), (45, 47, 600), (267, 47, 700),
    # Eastern Kingdoms, south (Alliance)
    (12, 1519, 290), (12, 40, 570), (12, 44, 500), (12, 10, 640), (44, 10, 500), (44, 46, 600), (10, 33, 600), (10, 8, 800),
    (8, 4, 500), (1, 1537, 215), (1, 38, 640), (38, 11, 360), (38, 3, 560), (3, 51, 480), (51, 46, 500),
    (1519, 1537, 300), (1519, 11, 420), (33, 17, 480),
    # Kalimdor
    (1637, 14, 260), (14, 17, 520), (1637, 17, 400), (17, 215, 560), (215, 1638, 200), (17, 406, 640), (17, 331, 700),
    (17, 400, 640), (17, 15, 640), (406, 331, 600), (406, 405, 700), (331, 148, 600), (331, 16, 700), (331, 361, 800),
    (141, 1657, 215), (405, 357, 700), (400, 357, 640), (400, 440, 640), (440, 490, 560), (440, 1377, 700), (490, 1377, 560),
    (15, 400, 640), (361, 618, 640), (361, 493, 400), (618, 493, 500),
    # links between continents (boat, zeppelin)
    (1637, 1497, 420), (1637, 33, 480), (148, 141, 300), (148, 11, 420), (1519, 148, 420),
    # Zephras Isle: skycutter to Dalaran and the Skyborne portal to Stormwind (Alliance), skycutter to Mulgore (Horde)
    (16593, 1519, 600), (16593, 215, 500),
    # Forever boats and zeppelins (official list): Menethil -> Southshore -> Auberdine loop, Menethil - Theramore,
    # Undercity - Grom'gol
    (11, 267, 420), (267, 148, 480), (11, 15, 420), (1497, 33, 480),
    # Riverglades: goblin ferry from Tanaris (Steamwheedle Port), roads from Redridge, Burning Steppes, Swamp, Badlands
    (440, 16591, 300), (44, 16591, 560), (46, 16591, 560), (8, 16591, 560), (3, 16591, 600),
    # Mount Hyjal: on foot through Darkwhisper Gorge (Winterspring)
    (618, 616, 600),
]

# modes of the links that are not on foot (for the journey text)
MODES = {frozenset((1519, 1537)): "tram", frozenset((1519, 11)): "boat", frozenset((33, 17)): "boat",
         frozenset((148, 11)): "boat", frozenset((1519, 148)): "boat", frozenset((148, 141)): "boat",
         frozenset((1637, 1497)): "zeppelin", frozenset((1637, 33)): "zeppelin",
         frozenset((16593, 1519)): "skycutter", frozenset((16593, 215)): "skycutter",
         frozenset((11, 267)): "boat", frozenset((267, 148)): "boat", frozenset((11, 15)): "boat",
         frozenset((1497, 33)): "zeppelin", frozenset((440, 16591)): "boat"}

# Era -> Forever: AreaID -> (sx, ox, sy, oy), from QuestieDB src/support/eraToForever.lua. ONLY for Era data (the
# dungeon entrances of dungeons.lua): the Forever flavor's quests, NPCs and objects are already Forever coordinates.
ERA_TO_FOREVER = {
    215: (0.8348002068275978, 7.007453108736848, 0.8349418225477033, 13.15387327724201),
    139: (0.8997577709204458, -1.6464926382438023, 0.9004358590984077, -3.7790494664060477),
    44: (0.9999996626080551, -5.086374584221827, 1.0, 0.0),
    1519: (0.7736792385183993, 19.680449646264936, 0.773826866980289, 24.433287807510073),
}

# Dungeons: the list comes from the Forever flavor's dungeons.lua (includes the NEW Forever dungeons:
# Hall of Thanes, Ruins of Lordaeron, Excavation Site: Wetlands, City of Dalaran). Here only the game data
# the file lacks (recommended levels and estimated minutes) for the Era dungeons; for the others they are
# derived from their quests' levels.
# official level ranges of the Forever-only dungeons (Blizzard): their quests alone give a wrong range
FOREVER_LEVELS = {"thehallofthane": (13, 18), "ruinsoflordaer": (15, 20), "excavationsite": (24, 29), "cityofdalaran": (28, 33)}

DUNGEON_META = {
    2437: ((13, 18), 25), 718: ((15, 25), 40), 1581: ((17, 24), 35), 209: ((22, 30), 35), 719: ((24, 32), 35),
    717: ((24, 30), 25), 721: ((26, 33), 50), 491: ((30, 38), 35), 796: ((34, 45), 45), 722: ((40, 48), 40),
    1337: ((41, 51), 45), 1176: ((44, 54), 45), 2100: ((45, 55), 50), 1477: ((50, 60), 50), 1584: ((52, 60), 60),
    1583: ((55, 60), 45), 2557: ((55, 60), 50), 2057: ((58, 60), 60), 2017: ((58, 60), 55),
}
DEFAULT_MINUTES = 35
# areas that are NOT leveling dungeons: raids, battlegrounds, tram, champions' halls
SKIP_INSTANCES = {2159, 1977, 3428, 3429, 2677, 2717, 3456, 2597, 3277, 3358, 2257, 2917, 2918}
RAID_AREAS = set(SKIP_INSTANCES)

# faction names for reputation tooltips
FACTIONS = {72: "Stormwind", 47: "Ironforge", 54: "Gnomeregan", 69: "Darnassus", 76: "Orgrimmar", 81: "Thunder Bluff",
            68: "Undercity", 530: "Darkspear", 609: "Cenarion Circle", 529: "Argent Dawn", 910: "Brood of Nozdormu",
            21: "Booty Bay", 369: "Gadgetzan", 470: "Ratchet", 577: "Everlook", 87: "Bloodsail", 270: "Zandalar",
            59: "Thorium Brotherhood", 349: "Ravenholdt", 70: "Syndicate", 92: "Gelkis", 93: "Magram", 509: "League of Arathor",
            510: "Defilers", 889: "Warsong", 890: "Silverwing", 730: "Stormpike", 729: "Frostwolf", 749: "Hydraxian Waterlords"}

XP_PAV = [40, 170, 250, 330, 330, 330, 630, 660, 660, 660, 660, 660, 660, 660, 930, 930, 930, 930,
          1230, 1230, 1230, 1230, 1230, 1230, 1230, 1230, 1230, 1230, 1840, 2450, 3120, 3800, 3800,
          3800, 3800, 3800, 3800, 3800, 3800, 3800, 3800, 3800, 4220, 4650, 4710]
XP_FIT = [50, 90, 140, 190, 250, 300, 350, 400, 460, 510, 570, 620, 670, 730, 780, 840, 890, 950,
          1000, 1060, 1120, 1170, 1230, 1280, 1340, 1400, 1450, 1510, 1570, 1620, 1680, 1740, 1800,
          1850, 1910, 1970, 2030, 2080, 2140, 2200, 2260, 2320, 2370, 2430, 2490]
# XP to level up (Classic 1-59). Indicative: at runtime UnitXPMax is used for the current level.
XP_TO_NEXT = [400, 900, 1400, 2100, 2800, 3600, 4500, 5400, 6500, 7600, 8800, 10100, 11400, 12900,
              14400, 16000, 17700, 19400, 21300, 23200, 25200, 27300, 29400, 31700, 34000, 36400,
              38900, 41400, 44300, 47400, 50800, 54500, 58600, 62800, 67100, 71600, 76100, 80800, 85700,
              90700, 95800, 101000, 106300, 111800, 117500, 123200, 129100, 135100, 141200, 147500, 153900,
              160400, 167100, 173900, 180800, 187900, 195000, 202300, 209800]


# ---------------------------------------------------------------- Lua parser
class Parser:
    NUM = re.compile(r"-?\d+(?:\.\d+)?(?:[eE][-+]?\d+)?")

    def __init__(self, text):
        self.t, self.i = text, 0

    def ws(self):
        while self.i < len(self.t) and self.t[self.i] in " \t\r\n":
            self.i += 1

    def value(self):
        self.ws()
        c = self.t[self.i]
        if c == "{":
            return self.table()
        if c in "\"'":
            return self.string(c)
        for lit, val in (("nil", None), ("true", True), ("false", False)):
            if self.t.startswith(lit, self.i):
                self.i += len(lit)
                return val
        m = self.NUM.match(self.t, self.i)
        if not m:
            raise ValueError("unexpected token %r" % self.t[self.i:self.i + 20])
        self.i = m.end()
        s = m.group(0)
        return float(s) if any(ch in s for ch in ".eE") else int(s)

    def string(self, q):
        self.i += 1
        out = []
        while self.t[self.i] != q:
            if self.t[self.i] == "\\":
                self.i += 1
                out.append({"n": "\n", "t": "\t"}.get(self.t[self.i], self.t[self.i]))
            else:
                out.append(self.t[self.i])
            self.i += 1
        self.i += 1
        return "".join(out)

    def table(self):
        self.i += 1
        arr, keyed = [], {}
        while True:
            self.ws()
            if self.t[self.i] == "}":
                self.i += 1
                break
            if self.t[self.i] == "[":
                self.i += 1
                k = self.value()
                self.ws()
                self.i += 1
                self.ws()
                self.i += 1
                keyed[k] = self.value()
            else:
                arr.append(self.value())
            self.ws()
            if self.t[self.i] == ",":
                self.i += 1
        return keyed if keyed else arr


ENTRY = re.compile(r"^\[(\d+)\] = (\{.*\}),?\s*$")


def load(kind):
    path = os.path.join(CACHE, FILES[kind])
    if not os.path.exists(path):
        sys.exit("missing %s: run tools/export_forever.py first" % path)
    out = {}
    with open(path, encoding="utf-8") as f:
        for line in f:
            m = ENTRY.match(line)
            if m:
                try:
                    out[int(m.group(1))] = Parser(m.group(2)).value()
                except Exception:
                    pass
    return out


def g(t, i):
    return t[i - 1] if isinstance(t, list) and len(t) >= i else None


def fwd(area, x, y):
    t = ERA_TO_FOREVER.get(area)
    if not t or x == -1 or y == -1:
        return x, y
    return x * t[0] + t[1], y * t[2] + t[3]


def r2(v):
    return round(v, 2)


SUPPORTED = {z["area"]: z for z in ZONES}
SORT_TO_ZONE = {}
for _z in ZONES:
    SORT_TO_ZONE[_z["area"]] = _z["area"]
    for _s in _z.get("extra_sort", []):
        SORT_TO_ZONE[_s] = _z["area"]


def parse_dungeons():
    """areaId -> (name, [alternative areas], parent zone, (zone, x, y)) from dungeons.lua (Forever)."""
    path = os.path.join(CACHE, "dungeons.lua")
    out = {}
    pat = re.compile(r'^\s*\[(\d+)\] = \{"([^"]+)",(nil|\{[^}]*\}),(\d+),\{\{(\d+),\s*([\d.]+),\s*([\d.]+)\}')
    for line in open(path, encoding="utf-8"):
        m = pat.match(line)
        if m:
            alts = [] if m.group(3) == "nil" else [int(x) for x in re.findall(r"\d+", m.group(3))]
            out[int(m.group(1))] = (m.group(2), alts, int(m.group(4)), (int(m.group(5)), float(m.group(6)), float(m.group(7))))
    return out


def dungeon_key(name):
    return re.sub(r"[^a-z0-9]+", "", name.lower())[:14]


DUNGEON_INFO = parse_dungeons()
DUNGEONS = []              # {id, area, areas, name, entrance}
DUNGEON_AREAS = {}         # area (wings/alternatives too) -> dungeon id
_BY_ID = {}
for _a, (_n, _alts, _par, _ent) in sorted(DUNGEON_INFO.items()):
    _id = dungeon_key(_n)
    if _id in _BY_ID:
        _BY_ID[_id]["areas"].append(_a)                    # another wing of the same dungeon
    else:
        _d = dict(id=_id, area=_a, areas=[_a], name=_n, entrance=_ent)
        DUNGEONS.append(_d)
        _BY_ID[_id] = _d
    if _a not in SKIP_INSTANCES:
        DUNGEON_AREAS[_a] = _id
        for _x in _alts:
            DUNGEON_AREAS[_x] = _id
RAID_ALL = set(RAID_AREAS)


def load_xp():
    """Real XP per quest: traces observed in Forever (priority) + classic database. {id: xp}."""
    xp = {}
    p1 = os.path.join(CACHE, "xp-classic.lua")
    p2 = os.path.join(CACHE, "xp-traces.lua")
    if os.path.exists(p1):
        for line in open(p1, encoding="utf-8"):
            m = re.match(r"\s*\[(\d+)\] = \{(\d+),\s*(\d+)\}", line)
            if m:
                xp[int(m.group(1))] = int(m.group(3))
    if os.path.exists(p2):
        for line in open(p2, encoding="utf-8"):
            m = re.match(r"\s*QuestXP\.db\[(\d+)\] = \{(\d+),\s*(\d+)\}", line)
            if m:
                xp[int(m.group(1))] = int(m.group(3))
    return xp


QUEST_XP = load_xp()


class Db:
    def __init__(self):
        self.quest = load("quest")
        self.npc = load("npc")
        self.obj = load("object")
        self.item = load("item")

    @staticmethod
    def _zones(sp):
        """spawn -> {zone: [(x, y)]} (accepts a dict or a positional list)."""
        if isinstance(sp, list):
            sp = {i + 1: v for i, v in enumerate(sp) if v is not None}
        res = {}
        if isinstance(sp, dict):
            for z, pts in sp.items():
                if isinstance(pts, list):
                    res[z] = [(p[0], p[1]) for p in pts if isinstance(p, list) and len(p) >= 2 and p[0] is not None]
        return res

    def name(self, kind, i):
        return g(self.npc.get(i), 1) if kind == "npc" else g(self.obj.get(i), 1)

    def spawn_zones(self, kind, i):
        sp = g(self.npc.get(i), 7) if kind == "npc" else g(self.obj.get(i), 4)
        # the Forever flavor's spawns are already in Forever coordinates: no conversion (it was applied twice)
        return {z: list(pts) for z, pts in self._zones(sp).items()}

    def item_zones(self, item_id):
        it = self.item.get(item_id)
        res = {}
        for n in g(it, 2) or []:
            for z, pts in self.spawn_zones("npc", n).items():
                res.setdefault(z, []).extend(pts)
        for o in g(it, 3) or []:
            for z, pts in self.spawn_zones("obj", o).items():
                res.setdefault(z, []).extend(pts)
        return res


def endpoint(db, ends):
    best = None
    for kind, ids in (("npc", g(ends, 1)), ("obj", g(ends, 2))):
        for i in ids or []:
            zs = db.spawn_zones(kind, i)
            sup = [z for z in zs if z in SUPPORTED and zs[z]]
            if sup:
                z = sup[0]
                x, y = zs[z][0]
                return {"n": db.name(kind, i), "z": z, "x": r2(x), "y": r2(y), "_id": i, "_k": kind}
            if best is None:
                for z in sorted(zs):
                    if zs[z]:
                        best = {"n": db.name(kind, i), "z": z, "x": r2(zs[z][0][0]), "y": r2(zs[z][0][1]), "_id": i, "_k": kind}
                        break
    if best:
        return best
    items = g(ends, 3)
    if items:
        return {"item": items[0]}
    return None


def clean(ep):
    return {k: v for k, v in ep.items() if not k.startswith("_")} if ep else ep


def npc_faction(db, ep):
    """'A' / 'H' if the NPC is friendly to one faction only, otherwise None."""
    if not ep or ep.get("_k") != "npc":
        return None
    fr = g(db.npc.get(ep["_id"]), 13)
    return fr if fr in ("A", "H") else None


def decimate(pts, n=6):
    if len(pts) <= n:
        return pts
    step = len(pts) / float(n)
    return [pts[int(i * step)] for i in range(n)]


def objective_zone_points(db, q):
    """[(type, id, name, {zone: [(x,y)]}, rank, amount)]"""
    res = []
    ob = g(q, 10) or []
    for oi in g(ob, 1) or []:
        i = g(oi, 1)
        npc = db.npc.get(i)
        res.append(("kill", i, g(oi, 2) or g(npc, 1), db.spawn_zones("npc", i), g(npc, 6) or 0))
    for oi in g(ob, 2) or []:
        i = g(oi, 1)
        res.append(("obj", i, g(oi, 2) or g(db.obj.get(i), 1), db.spawn_zones("obj", i), 0))
    for oi in g(ob, 3) or []:
        i = g(oi, 1)
        res.append(("item", i, g(oi, 2) or g(db.item.get(i), 1), db.item_zones(i), 0))
    for oi in g(ob, 5) or []:
        zs, rank = {}, 0
        for c in g(oi, 1) or []:
            for z, pts in db.spawn_zones("npc", c).items():
                zs.setdefault(z, []).extend(pts)
            rank = max(rank, g(db.npc.get(c), 6) or 0)
        res.append(("kill", g(oi, 2), g(oi, 3), zs, rank))
    trig = g(q, 9)
    if trig:
        zs = g(trig, 2)
        d = {}
        for z, pts in Db._zones(zs).items():
            d[z] = list(pts)
        res.append(("trigger", None, g(trig, 1), d, 0))
    return res


def ends_ok(start, fin):
    def valid(p, allow_item):
        if p is None:
            return False
        if p.get("item"):
            return allow_item
        return p.get("z") in SUPPORTED and p.get("x", -1) != -1
    return valid(start, True) and valid(fin, False)


def build(db):
    base = {}
    for qid, q in db.quest.items():
        sort = g(q, 17)
        if sort is not None and sort < 0 and sort not in KEEP_NEG_SORTS:
            continue                                   # events, seasonal, professions, etc.
        if (g(q, 24) or 0) & 1:
            continue                                   # repeatable
        if g(q, 18) or g(q, 30) or g(q, 35) or g(q, 31) or g(q, 19):
            continue                                   # require a profession / spell / reputation / specialization
        lvl = g(q, 5) or 0
        if lvl > MAX_LEVEL:
            continue
        start, fin = endpoint(db, g(q, 2)), endpoint(db, g(q, 3))
        if not ends_ok(start, fin):
            continue
        obz = objective_zone_points(db, q)
        if sort in RAID_ALL or any(any(z in RAID_ALL and pts for z, pts in zs.items()) for _, _, _, zs, _ in obz):
            continue
        inst = DUNGEON_AREAS.get(sort)
        if not inst:
            for _, _, _, zs, _ in obz:
                ind = sum(len(p) for z, p in zs.items() if z in DUNGEON_AREAS)
                out = sum(len(p) for z, p in zs.items() if z not in DUNGEON_AREAS)
                if ind > 0 and out == 0:
                    inst = DUNGEON_AREAS[next(z for z in zs if z in DUNGEON_AREAS and zs[z])]
                    break
        home = None
        for cand in (start and start.get("z"), fin and fin.get("z"), SORT_TO_ZONE.get(sort)):
            if cand in SUPPORTED:
                home = cand
                break
        fs, ff = npc_faction(db, start), npc_faction(db, fin)
        if fs and ff and fs != ff:
            continue                                   # starts for one faction and ends for the other: unreachable
        base[qid] = dict(q=q, start=start, fin=fin, obz=obz, inst=inst, home=home, lvl=lvl, sort=sort, fac=fs or ff)

    # pruning: a quest stays only if its prerequisites are in the set (no broken chains)
    changed = True
    while changed:
        changed = False
        for qid in list(base):
            q = base[qid]["q"]
            bad = any(p not in base for p in (g(q, 12) or []))
            pre = g(q, 13) or []
            if pre and not any(p in base for p in pre):
                bad = True
            par = g(q, 25)
            if par and par not in base:
                bad = True
            if bad:
                del base[qid]
                changed = True

    chain = {}
    stack = [(i, b["inst"]) for i, b in base.items() if b["inst"]]
    while stack:
        qid, dg = stack.pop()
        for key in (13, 12):
            for pre in g(base[qid]["q"], key) or []:
                if pre in base and pre not in chain and not base[pre]["inst"]:
                    chain[pre] = dg
                    stack.append((pre, dg))

    records = {}
    for qid, b in sorted(base.items()):
        q = b["q"]
        start, fin = b["start"], b["fin"]
        prio = [z for z in (start and start.get("z"), fin and fin.get("z"), SORT_TO_ZONE.get(b["sort"])) if z]
        oz = None
        for z in prio:
            if any(zs.get(z) for _, _, _, zs, _ in b["obz"]):
                oz = z
                break
        if oz is None:
            best = {}
            for _, _, _, zs, _ in b["obz"]:
                for z, pts in zs.items():
                    if z in SUPPORTED:
                        best[z] = best.get(z, 0) + len(pts)
            if best:
                oz = max(best, key=best.get)
        objs, elite = [], False
        for kind, i, nm, zs, rank in b["obz"]:
            o = {"t": kind}
            if i:
                o["id"] = i
            if nm:
                o["name"] = nm
            pts = zs.get(oz, []) if oz else []
            if pts:
                c = (sum(p[0] for p in pts) / len(pts), sum(p[1] for p in pts) / len(pts))
                o["c"] = [r2(c[0]), r2(c[1])]
                o["p"] = [[r2(a), r2(b2)] for a, b2 in decimate(pts)]
            if kind == "kill" and rank in (1, 2, 3):
                elite = True
            objs.append(o)
        rec = {"name": g(q, 1), "lvl": b["lvl"], "min": g(q, 4) or 1, "s": clean(start), "f": clean(fin), "o": objs}
        if b["fac"]:
            rec["fac"] = b["fac"]
        txt = g(q, 8)
        if isinstance(txt, list):
            txt = " ".join(t for t in txt if isinstance(t, str))
        if isinstance(txt, str):
            txt = re.sub(r"\s+", " ", txt).strip()
            if txt:
                rec["txt"] = txt[:180]
        if oz:
            rec["oz"] = oz
        for key, idx in (("pre", 13), ("preAll", 12), ("next", 22), ("parent", 25), ("excl", 16)):
            v = g(q, idx)
            if v:
                rec[key] = v
        if qid in QUEST_XP:
            rec["xp"] = QUEST_XP[qid]                      # real XP (Forever traces / classic)
        if g(q, 32):
            rec["maxl"] = g(q, 32)
        if g(q, 7):
            rec["classes"] = g(q, 7)
        if g(q, 6):                                   # 0 / nil = all races
            rec["races"] = g(q, 6)
        rep = [[p[0], p[1]] for p in (g(q, 26) or []) if isinstance(p, list) and len(p) >= 2 and p[0] and p[1]]
        if rep:
            rec["rep"] = rep
        if b["inst"]:
            rec["inst"] = b["inst"]
        elif qid in chain:
            rec["chain"] = chain[qid]
        if elite and not b["inst"]:
            rec["elite"] = True
        records[qid] = (rec, b["home"] if b["home"] in SUPPORTED else None)
    return records


IDENT = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*$")


def lua(v):
    if v is None:
        return "nil"
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, int):
        return str(v)
    if isinstance(v, float):
        return repr(round(v, 3))
    if isinstance(v, str):
        return '"%s"' % v.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n")
    if isinstance(v, (list, tuple)):
        return "{" + ",".join(lua(x) for x in v) + "}"
    parts = []
    for k in sorted(v, key=lambda x: (isinstance(x, str), x)):
        if v[k] is None:
            continue
        key = k if isinstance(k, str) and IDENT.match(k) else "[%s]" % lua(k)
        parts.append("%s=%s" % (key, lua(v[k])))
    return "{" + ",".join(parts) + "}"


HEADER = ("-- GENERATED by tools/extract.py (source: QuestieDB, Forever flavor, GPL-3.0). DO NOT EDIT BY HAND.\n"
          "local _, OFA = ...\n")


def write(path, text):
    with open(path, "w", encoding="utf-8") as f:
        f.write(text)


def main():
    out = os.path.normpath(os.path.join(HERE, "..", "Data"))
    os.makedirs(out, exist_ok=True)
    for f in os.listdir(out):
        if f.startswith("Quests_") and f.endswith(".lua"):
            os.remove(os.path.join(out, f))
    db = Db()
    records = build(db)

    by_file = {}
    for qid, (rec, home) in records.items():
        key = SUPPORTED[home]["key"] if home else "Other"
        by_file.setdefault(key, []).append((qid, rec))
    files = []
    for key in [z["key"] for z in ZONES] + ["Other"]:
        rows = by_file.get(key)
        if not rows:
            continue
        fn = "Quests_%s.lua" % key
        files.append(fn)
        body = HEADER + "OFA.Data = OFA.Data or {}\nOFA.Data.quests = OFA.Data.quests or {}\nlocal Q = OFA.Data.quests\n"
        body += "".join("Q[%d]=%s\n" % (qid, lua(rec)) for qid, rec in rows)
        write(os.path.join(out, fn), body)

    zl = {}
    for z in ZONES:
        zl[z["area"]] = {k: z[k] for k in ("name", "ui", "min", "max", "faction", "cont", "race") if k in z}
        if z.get("hub"):
            zl[z["area"]]["hub"] = True
    write(os.path.join(out, "Zones.lua"), HEADER + "OFA.Zones = " + lua(zl) + "\nOFA.ZoneEdges = " +
          lua([list(e) + [MODES.get(frozenset(e[:2]), "walk")] for e in EDGES]) + "\nOFA.FactionNames = " + lua(FACTIONS) + "\n")

    dl = []
    for d in DUNGEONS:
        inst_q = [(i, r) for i, (r, _) in records.items() if r.get("inst") == d["id"]]
        if not inst_q:
            continue                                       # no leveling quests: not a dungeon for us
        z, x, y = d["entrance"]
        if z not in SUPPORTED:
            print("  dungeon without an entrance in a supported zone, skipped:", d["name"], z)
            continue
        qids = sorted(i for i, (r, _) in records.items() if r.get("inst") == d["id"] or r.get("chain") == d["id"])
        meta = next((DUNGEON_META[a] for a in d["areas"] if a in DUNGEON_META), None)
        if meta:
            rec, minutes = meta
        else:
            lo = max(1, min((r.get("min") or 1) for _, r in inst_q))
            hi = min(60, max((r.get("lvl") or lo) for _, r in inst_q) + 2)
            rec, minutes = FOREVER_LEVELS.get(d["id"], (lo, max(lo, hi))), DEFAULT_MINUTES
        verify = z in ERA_TO_FOREVER
        x, y = fwd(z, x, y)
        dl.append({"id": d["id"], "name": d["name"], "rec": list(rec), "minutes": minutes,
                   "entrance": {"z": z, "x": r2(x), "y": r2(y)}, "verify": verify, "quests": qids,
                   "new": (meta is None) or None})
    dl.sort(key=lambda d: (d["rec"][0], d["name"]))
    write(os.path.join(out, "Dungeons.lua"), HEADER + "OFA.Dungeons = " + lua(dl) + "\n")

    qxp = [int(round(math.sqrt(a * b), -1)) for a, b in zip(XP_PAV, XP_FIT)]
    for i in range(1, len(qxp)):
        qxp[i] = max(qxp[i], qxp[i - 1])
    while len(qxp) < 60:
        qxp.append(qxp[-1] + 60)
    write(os.path.join(out, "XP.lua"), HEADER +
          "-- Estimates: the real XP of quests in the log is read at runtime.\n"
          "OFA.XP = {quest=%s,toNext=%s}\n" % (lua(qxp), lua(XP_TO_NEXT)))

    # update the list of data files in the .toc (between the markers)
    toc = os.path.join(HERE, "..", "SousouPath.toc")
    t = open(toc, encoding="utf-8").read()
    block = "# DATA-BEGIN\nData\\Zones.lua\nData\\XP.lua\nData\\Dungeons.lua\nData\\Services.lua\n" + "".join("Data\\%s\n" % f for f in files) + "# DATA-END"
    t2 = re.sub(r"# DATA-BEGIN.*?# DATA-END", lambda m: block, t, flags=re.S)
    write(toc, t2)

    n = len(records)
    n_inst = sum(1 for r, _ in records.values() if r.get("inst"))
    n_new = sum(1 for i in records if i >= 90000)
    print("total quests: %d (new in Forever: %d) | dungeons: %d | elite: %d" %
          (n, n_new, n_inst, sum(1 for r, _ in records.values() if r.get("elite"))))
    for d in dl:
        print("  %-16s lvl %2d-%2d  linked quests: %3d%s" % (d["id"], d["rec"][0], d["rec"][1], len(d["quests"]), "  (NEW in Forever)" if d.get("new") else ""))
    n_xp = sum(1 for r, _ in records.values() if "xp" in r)
    print("quests with real XP: %d/%d" % (n_xp, n))
    print("files:", len(files) + 3)


if __name__ == "__main__":
    main()
