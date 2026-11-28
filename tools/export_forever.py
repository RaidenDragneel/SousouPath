#!/usr/bin/env python3
"""
Exports the QuestieDB FOREVER database (base + corrections + Forever delta + traces) to plain
files, one line per entity: tools/cache/forever{Quest,Npc,Object,Item}.txt

Uses the repository's official generator (Lua 5.1, run with lupa), so the result is what Questie
would use. Needs the repository:  https://github.com/Questie/QuestieDB  (GPL-3.0)

    python3 tools/export_forever.py /path/to/QuestieDB [/path/to/QuestieDB-1.1.3-Forever.zip]
"""
import os
import sys

from lupa.lua51 import LuaRuntime

DRIVER = r'''
local config = dofile("src/config.lua")
local flavorLoader = dofile("generator/flavor.lua")
local flavor
for _, f in ipairs(config.flavors) do if f.name == "Forever" then flavor = f end end
assert(flavor, "Forever flavor not found in src/config.lua")
local loaded, stats = flavorLoader.load(flavor, nil, true)

local ser
local function serRow(v)             -- entity row: always positional (field N = index N)
  local maxn = 0
  for k in pairs(v) do if type(k) == "number" and k > maxn then maxn = k end end
  local parts = {}
  for i = 1, maxn do parts[#parts + 1] = ser(v[i]) end
  return "{" .. table.concat(parts, ",") .. "}"
end
ser = function(v)
  local t = type(v)
  if t == "nil" then return "nil" end
  if t == "boolean" or t == "number" then return tostring(v) end
  if t == "string" then return string.format("%q", v):gsub("\\\n", "\\n") end
  if t == "table" then
    local maxn, hasKeyed, count = 0, false, 0
    for k in pairs(v) do
      count = count + 1
      if type(k) == "number" and k >= 1 and k % 1 == 0 then if k > maxn then maxn = k end else hasKeyed = true end
    end
    if maxn > 2 * count + 8 then hasKeyed = true end      -- sparse table (e.g. spawns by zone): explicit keys
    local parts = {}
    if hasKeyed then
      local keys = {}
      for k in pairs(v) do keys[#keys + 1] = k end
      table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
      for _, k in ipairs(keys) do parts[#parts + 1] = "[" .. ser(k) .. "]=" .. ser(v[k]) end
    else
      for i = 1, maxn do parts[#parts + 1] = ser(v[i]) end
    end
    return "{" .. table.concat(parts, ",") .. "}"
  end
  return "nil"
end

local counts = {}
for name, entry in pairs(loaded) do
  local ids = {}
  for id in pairs(entry.entities) do ids[#ids + 1] = id end
  table.sort(ids)
  local out = assert(io.open(OUTDIR .. "/forever" .. name .. ".txt", "w"))
  for _, id in ipairs(ids) do out:write(string.format("[%d] = %s,\n", id, serRow(entry.entities[id]))) end
  out:close()
  counts[#counts + 1] = name .. "=" .. #ids
end
table.sort(counts)
return table.concat(counts, " ") .. " | corrections: " .. tostring(stats.applied)
'''

def main():
    if len(sys.argv) < 2:
        print(__doc__)
        sys.exit(1)
    repo = os.path.abspath(sys.argv[1])
    out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "cache")
    os.makedirs(out, exist_ok=True)
    os.chdir(repo)
    lua = LuaRuntime(unpack_returned_tuples=True)
    lua.globals().OUTDIR = out
    lua.execute("os.exit = function(c) error('os.exit(' .. tostring(c) .. ')') end")
    print(lua.execute(DRIVER))
    import shutil
    # Forever flavor support files: from the QuestieDB-x.y.z-Forever.zip package (2nd argument) if present,
    # otherwise from the repository (the repo's dungeons.lua lacks the new Forever dungeons)
    if len(sys.argv) > 2:
        import zipfile
        with zipfile.ZipFile(sys.argv[2]) as z:
            for src, dst in (("support/Forever/Zones/dungeons.lua", "dungeons.lua"),
                             ("support/Forever/QuestXP/xpDB-classic.lua", "xp-classic.lua"),
                             ("support/Forever/QuestXP/xpDB-traces.lua", "xp-traces.lua")):
                name = [n for n in z.namelist() if n.endswith(src)][0]
                with z.open(name) as f, open(os.path.join(out, dst), "wb") as o:
                    o.write(f.read())
    else:
        shutil.copy(os.path.join(repo, "support", "Zones", "dungeons.lua"), os.path.join(out, "dungeons.lua"))


if __name__ == "__main__":
    main()
