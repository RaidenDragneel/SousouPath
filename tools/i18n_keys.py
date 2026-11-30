#!/usr/bin/env python3
"""Lists the English texts of the addon to translate (Locales/*.lua): every Tr("...") in the code, the label tables
read through OFA.TT / Tr(var), and the shared strings of Core/Locale.lua. Prints the keys missing in each locale.

    python3 tools/i18n_keys.py            (report)
    python3 tools/i18n_keys.py --json     (all keys, JSON list)
"""
import glob, json, os, re, sys
ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
LIT = r'"((?:[^"\\]|\\.)*)"'
keys = []
def add(k):
    if k not in keys: keys.append(k)
for f in sorted(glob.glob(ROOT + "/Core/*.lua") + glob.glob(ROOT + "/UI/*.lua")):
    src = open(f, encoding="utf-8").read()
    for m in re.finditer(r'Tr\(' + LIT + r'\)', src):
        add(m.group(1))
    # label tables translated when read
    for m in re.finditer(r'OFA\.TT\(\{(.*?)\}\)', src, re.S):
        for v in re.findall(r'=\s*' + LIT, m.group(1)):
            add(v)
# tables read through Tr(var): tabs, headers, verbs, steps, styles, bands, factions, races, languages, shared strings
EXTRA_SRC = [
    ("UI/Window.lua", r'label = ' + LIT), ("UI/Window.lua", r'\{ ' + LIT + r', \d+ \}'),
    ("UI/Window.lua", r'= \{ ' + LIT + r', (?:ST_COLOR|\{)'),
    ("UI/Wizard.lua", r'STEP_NAMES = \{(.*?)\}'), ("UI/Skin.lua", r'(?:name|desc) = ' + LIT),
    ("Core/Profiles.lua", r'label = ' + LIT), ("UI/ZoneBanners.lua", r'\{ ' + LIT + r', [\d.]+, '),
    ("Core/ZonePicker.lua", r'START_OF = \{(.*?)\}'), ("Core/Locale.lua", r'\{ "\w+", ' + LIT + r' \}'),
    ("Core/Locale.lua", r'^\s+\w+ = ' + LIT),
]
for f, pat in EXTRA_SRC:
    src = open(os.path.join(ROOT, f), encoding="utf-8").read()
    for m in re.finditer(pat, src, re.S | re.M):
        g = m.group(1)
        if pat.endswith(r'\}') and '(.*?)' in pat:
            for v in re.findall(LIT, g): add(v)
        else:
            add(g)
for extra in ("Language", "Language of the texts", "Auto (game client)"):
    add(extra)
if "--json" in sys.argv:
    print(json.dumps(keys, ensure_ascii=False, indent=0)); sys.exit()
print("texts to translate:", len(keys))
for f in sorted(glob.glob(ROOT + "/Locales/*.lua")):
    have = set(re.findall(r'^\s*\[' + LIT + r'\]\s*=', open(f, encoding="utf-8").read(), re.M))
    miss = [k for k in keys if k not in have]
    extra = [k for k in have if k not in keys]
    print("%s: %d translated, %d missing, %d unused" % (os.path.basename(f), len(keys) - len(miss), len(miss), len(extra)))
    for k in miss[:10]: print("   missing:", k)
