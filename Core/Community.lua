local ADDON, OFA = ...
-- Quest facts recorded by the SousouPath players (yours: Core/Recorder.lua, the others': Core/Sync.lua), used to
-- correct the quest data in memory (never saved into it):
--   * where the quest giver / the turn-in really is: yours wins; otherwise two players who agree;
--   * where the objectives are (quests with one objective): two players who agree;
--   * a quest whose giver is not there or does not offer it: reported by two players and accepted by none, it
--     leaves the routes.
--   * the notes players write on a quest (UI/Notes.lua): shown in the quest tooltip, as they are (no voting).
-- A report is text: one quest per record, "~" between records:
--   <quest>:a<zone>,<x>,<y>;f<zone>,<x>,<y>;o<zone>,<x>,<y>/<zone>,<x>,<y>;m<A or N>;l<level>;n<note>
-- The note keeps letters and digits, every other byte is "-" and two hex digits ("Kill-20the-20boar").
local C = {}
OFA.Community = C

local MAX_REPORT = 30000      -- characters
local MAX_QUESTS = 3000
local AGREE = 2.5             -- map units: two positions this close are the same place
local MOVE = 2                -- a position that far from the data is a correction
local MAX_NOTE = 120          -- bytes of a note
local NOTES_SHOWN = 5         -- other players' notes kept per quest

-- a note as it may be kept and shown: no escape codes (colors, links, textures), no control characters,
-- one line, at most MAX_NOTE bytes (never cutting a letter in two); nil when nothing is left
function C.CleanNote(s)
  if type(s) ~= "string" then return nil end
  s = s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|H.-|h(.-)|h", "%1"):gsub("|[TA].-|[ta]", "")
  s = s:gsub("|", ""):gsub("%c", " "):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
  if #s > MAX_NOTE then
    local cut = MAX_NOTE
    while cut > 0 and s:byte(cut + 1) and s:byte(cut + 1) >= 128 and s:byte(cut + 1) < 192 do cut = cut - 1 end
    s = s:sub(1, cut):gsub(" $", "")
  end
  if s == "" then return nil end
  return s
end
C.MAX_NOTE = MAX_NOTE
local function noteEnc(s) return (s:gsub("[^%w]", function(c) return string.format("-%02X", c:byte()) end)) end
local function noteDec(v)
  if #v > MAX_NOTE * 3 or not v:match("^[%w%-]+$") or v:gsub("%-%x%x", ""):find("%-") then return nil end
  return (v:gsub("%-(%x%x)", function(h) return string.char(tonumber(h, 16)) end))
end

local function pt(z, x, y)
  z, x, y = tonumber(z), tonumber(x), tonumber(y)
  if not (z and x and y) or z < 1 or z > 99999 or x < 0 or x > 100 or y < 0 or y > 100 then return nil end
  return { z, x, y }
end
local function ptStr(p) return string.format("%d,%.1f,%.1f", p[1], p[2], p[3]) end

-- your records (SousouPathDB.contrib.q) as a report
function C.Encode(q)
  local out = {}
  local ids = {}
  for id in pairs(q or {}) do ids[#ids + 1] = id end
  table.sort(ids)
  for _, id in ipairs(ids) do
    local e = q[id]
    local parts = {}
    if e.a then parts[#parts + 1] = "a" .. ptStr(e.a) end
    if e.f then parts[#parts + 1] = "f" .. ptStr(e.f) end
    if e.o and #e.o > 0 then
      local os = {}
      for _, p in ipairs(e.o) do os[#os + 1] = ptStr(p) end
      parts[#parts + 1] = "o" .. table.concat(os, "/")
    end
    if e.m then parts[#parts + 1] = "m" .. e.m end
    if e.l then parts[#parts + 1] = "l" .. e.l end
    local note = C.CleanNote(e.n)
    if note then parts[#parts + 1] = "n" .. noteEnc(note) end
    if #parts > 0 then out[#out + 1] = id .. ":" .. table.concat(parts, ";") end
  end
  return table.concat(out, "~")
end

-- a report back to records; nil if anything is out of place (checked strictly, never run as code)
function C.Decode(s)
  if type(s) ~= "string" or #s > MAX_REPORT or s:find("[^%w%.,;:/~%-]") then return nil end
  local q, n = {}, 0
  if s == "" then return q end
  for rec in (s .. "~"):gmatch("([^~]*)~") do
    n = n + 1
    if n > MAX_QUESTS then return nil end
    local id, body = rec:match("^(%d+):(.+)$")
    id = tonumber(id)
    if not id or id > 9999999 then return nil end
    local e = {}
    for part in (body .. ";"):gmatch("([^;]*);") do
      local k, v = part:sub(1, 1), part:sub(2)
      if k == "a" or k == "f" then
        local p = pt(v:match("^(%d+),([%d%.]+),([%d%.]+)$"))
        if not p then return nil end
        e[k] = p
      elseif k == "o" then
        e.o = {}
        for one in (v .. "/"):gmatch("([^/]*)/") do
          local p = pt(one:match("^(%d+),([%d%.]+),([%d%.]+)$"))
          if not p or #e.o >= 8 then return nil end
          e.o[#e.o + 1] = p
        end
      elseif k == "m" then
        if v ~= "A" and v ~= "N" then return nil end
        e.m = v
      elseif k == "l" then
        local l = tonumber(v)
        if not l or l < 1 or l > 60 then return nil end
        e.l = l
      elseif k == "n" then
        local raw = noteDec(v)
        if not raw then return nil end
        e.n = C.CleanNote(raw)          -- nothing left once cleaned: no note, the rest is fine
      else
        return nil
      end
    end
    q[id] = e
  end
  return q
end

-- the centre of the positions that agree (at least `need` players); nil if they do not
local function agreed(list, need)
  local best, bn
  for _, p in ipairs(list) do
    local group = {}
    for _, o in ipairs(list) do
      if o[1] == p[1] and math.abs(o[2] - p[2]) <= AGREE and math.abs(o[3] - p[3]) <= AGREE then group[#group + 1] = o end
    end
    if #group >= need and (not bn or #group > bn) then best, bn = group, #group end
  end
  if not best then return nil end
  local x, y = 0, 0
  for _, o in ipairs(best) do x, y = x + o[2], y + o[3] end
  return { best[1][1], x / #best, y / #best }
end
local function far(ep, p)
  return not (ep and ep.x) or ep.z ~= p[1] or math.abs(ep.x - p[2]) > MOVE or math.abs(ep.y - p[3]) > MOVE
end

-- the data as shipped, kept to undo the corrections when they are worked out again
local orig = {}
local function save(q)
  if orig[q.id] then return end
  local o = { s = q.s and { z = q.s.z, x = q.s.x, y = q.s.y }, f = q.f and { z = q.f.z, x = q.f.x, y = q.f.y },
    oz = q.oz, c = q.o and q.o[1] and q.o[1].c, missing = q.communityMissing }
  orig[q.id] = o
end
local function restore()
  for id, o in pairs(orig) do
    local q = OFA.Data.quests[id]
    if q then
      if o.s and q.s then q.s.z, q.s.x, q.s.y = o.s.z, o.s.x, o.s.y end
      if o.f and q.f then q.f.z, q.f.x, q.f.y = o.f.z, o.f.x, o.f.y end
      q.oz = o.oz
      if q.o and q.o[1] then q.o[1].c = o.c end
      q.communityMissing = o.missing
    end
  end
  orig = {}
end

-- apply: own records (mine) and the other players' reports (list of decoded records)
function C.Apply(mine, others)
  restore()
  local notes = {}
  C.notes = notes
  local by = {}                                   -- quest -> { a = {..}, f = {..}, o = {..}, m = n, got = n }
  local function add(q, own)
    for id, e in pairs(q or {}) do
      local b = by[id] or { a = {}, f = {}, o = {}, m = 0, got = 0 }
      by[id] = b
      if e.a then b.a[#b.a + 1] = e.a; b.got = b.got + 1; if own then b.ownA = e.a end end
      if e.f then b.f[#b.f + 1] = e.f; if own then b.ownF = e.f end end
      if e.o and #e.o > 0 then
        local x, y = 0, 0
        for _, p in ipairs(e.o) do x, y = x + p[2], y + p[3] end
        b.o[#b.o + 1] = { e.o[1][1], x / #e.o, y / #e.o }
      end
      if e.m and not e.a then b.m = b.m + 1 end
      if e.n and not own then
        local list = notes[id] or {}
        notes[id] = list
        local dup = false
        for _, t in ipairs(list) do if t:lower() == e.n:lower() then dup = true end end
        if not dup and #list < NOTES_SHOWN then list[#list + 1] = e.n end
      end
    end
  end
  add(mine, true)
  for _, r in ipairs(others or {}) do add(r, false) end
  local n = 0
  for id, b in pairs(by) do
    local q = OFA.Data.quests[id]
    if q then
      local a = b.ownA or agreed(b.a, 2)
      if a and q.s and far(q.s, a) then save(q); q.s.z, q.s.x, q.s.y = a[1], a[2], a[3]; n = n + 1 end
      local f = b.ownF or agreed(b.f, 2)
      if f and q.f and far(q.f, f) then save(q); q.f.z, q.f.x, q.f.y = f[1], f[2], f[3]; n = n + 1 end
      local o = agreed(b.o, 2)
      if o and q.o and #q.o == 1 and q.o[1].c and (q.oz ~= o[1] or far({ z = q.oz, x = q.o[1].c[1], y = q.o[1].c[2] }, o)) then
        save(q); q.oz = o[1]; q.o[1].c = { o[2], o[3] }; n = n + 1
      end
      if b.m >= 2 and b.got == 0 then save(q); q.communityMissing = true; n = n + 1 end
    end
  end
  C.applied = n
  if OFA.Router and OFA.Router.Reprepare then OFA.Router.Reprepare() end
  return n
end

-- everything known now: your records and the reports received (Sync)
function C.Refresh()
  local mine = SousouPathDB and SousouPathDB.contrib and SousouPathDB.contrib.q
  local others = {}
  -- reports merged into this version of the addon (Data/Community.lua, tools/merge_reports.py)
  for _, r in ipairs(OFA.CommunityReports or {}) do
    local d = C.Decode(r)
    if d then others[#others + 1] = d end
  end
  local sync = SousouPathDB and SousouPathDB.sync
  for cid, r in pairs((sync and sync.reports) or {}) do
    local own = SousouPathDB.contrib and SousouPathDB.contrib.id
    if cid ~= own then
      local d = C.Decode(r.d)
      if d then others[#others + 1] = d end
    end
  end
  return C.Apply(mine, others)
end

-- notes on a quest: yours (nil if none) and the other players' (list)
function C.Notes(qid)
  local c = SousouPathDB and SousouPathDB.contrib
  local e = c and c.q and c.q[qid]
  return e and C.CleanNote(e.n), (C.notes and C.notes[qid]) or {}
end
