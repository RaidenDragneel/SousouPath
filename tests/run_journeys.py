#!/usr/bin/env python3
"""Full 1 -> 60 careers for every race/class combination. Usage: python3 tests/run_journeys.py"""
import glob, os, sys
from lupa.lua51 import LuaRuntime
root = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
lua = LuaRuntime(unpack_returned_tuples=True)
g = lua.globals()
g.ROOT = root
files = sorted(os.path.basename(p) for p in glob.glob(os.path.join(root, "Data", "Quests_*.lua")))
g.DATA_FILES = lua.table_from(files)
try:
    lua.execute(open(os.path.join(root, "tests", "journey.lua"), encoding="utf-8").read())
except Exception as e:
    print("ERROR:", e)
    sys.exit(1)
