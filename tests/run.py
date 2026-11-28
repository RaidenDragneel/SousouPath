#!/usr/bin/env python3
"""Runs tests/sim.lua with Lua 5.1 (lupa). Usage: python3 tests/run.py"""
import glob, os, sys
from lupa.lua51 import LuaRuntime

root = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
lua = LuaRuntime(unpack_returned_tuples=True)
g = lua.globals()
g.ROOT = root
files = sorted(os.path.basename(p) for p in glob.glob(os.path.join(root, "Data", "Quests_*.lua")))
g.DATA_FILES = lua.table_from(files)
src = open(os.path.join(root, "tests", "sim.lua"), encoding="utf-8").read()
try:
    lua.execute(src)
except Exception as e:
    print("ERROR:", e)
    sys.exit(1)
