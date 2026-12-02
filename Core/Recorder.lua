local ADDON, OFA = ...
-- What you see while you play, kept to share with the other SousouPath players (Core/Sync.lua) and to correct the
-- quest data for everyone (Core/Community.lua). Only quest facts, with the positions where they happen:
--   a = where you accepted the quest (you stand at the quest giver), f = where you turned it in,
--   o = a few spots where its objectives moved on (a kill, a loot), m = the giver was not there ("A") or did not
--   offer it ("N") when the route sent you (the popup of Core/Availability.lua, when you skip it), l = your level,
--   n = the note you wrote on the quest (UI/Notes.lua), shared with the rest.
-- Nothing else: no names, no chat, no items, no gold. Saved in SousouPathDB.contrib, tagged with a random code.
local R = {}
OFA.Recorder = R

local MAX_OBJ = 6           -- objective spots kept per quest
local SPOT_GAP = 3          -- map units between two kept spots

local function db()
  if not SousouPathDB then return nil end
  local c = SousouPathDB.contrib
  if type(c) ~= "table" then
    c = { v = 0, q = {} }
    SousouPathDB.contrib = c
  end
  if not c.id then
    local s = ""
    for i = 1, 8 do local k = math.random(1, 32); s = s .. string.sub("abcdefghijkmnpqrstuvwxyz23456789", k, k) end
    c.id = s
  end
  c.q = c.q or {}
  return c
end
R.DB = db

local function here()
  local p = OFA.GetPlayerPos and OFA.GetPlayerPos()
  if not (p and p.z and p.x and p.y) then return nil end
  return { p.z, math.floor(p.x * 10 + 0.5) / 10, math.floor(p.y * 10 + 0.5) / 10 }
end

local function entry(qid)
  local c = db()
  if not (c and type(qid) == "number" and OFA.Data.quests[qid]) then return nil, c end
  c.q[qid] = c.q[qid] or {}
  return c.q[qid], c
end
local function changed(c) c.v = (c.v or 0) + 1 end
local function level() local l = UnitLevel and UnitLevel("player"); return type(l) == "number" and l or nil end

function R.Accepted(qid)
  local e, c = entry(qid)
  local p = here()
  if not (e and p) then return end
  e.a, e.l, e.m = p, level(), nil
  changed(c)
end

function R.TurnedIn(qid)
  local e, c = entry(qid)
  local p = here()
  if not (e and p) then return end
  e.f = p
  changed(c)
end

function R.Missing(qid, why)
  local e, c = entry(qid)
  if not e or e.a then return end          -- you did get it once: it is not missing
  e.m, e.l = (why == "N") and "N" or "A", level()
  changed(c)
end

-- your note on a quest (empty: removed); it is shared with your quest facts
function R.SetNote(qid, text)
  local e, c = entry(qid)
  if not e then return false end
  local n = OFA.Community.CleanNote(text)
  if n == e.n then return true end
  e.n = n
  changed(c)
  return true
end

-- objectives moved on: keep the spot (a few per quest, apart from each other)
function R.Progress(qid)
  local e, c = entry(qid)
  local p = here()
  if not (e and p) then return end
  e.o = e.o or {}
  if #e.o >= MAX_OBJ then return end
  for _, s in ipairs(e.o) do
    if s[1] == p[1] and math.abs(s[2] - p[2]) < SPOT_GAP and math.abs(s[3] - p[3]) < SPOT_GAP then return end
  end
  e.o[#e.o + 1] = p
  changed(c)
end

-- objective counts of the quests in your log, to see when one moves on
local last = {}
function R.ScanLog(active)
  for id, a in pairs(active or {}) do
    local sum = 0
    for _, o in ipairs(a.objectives or {}) do sum = sum + (tonumber(o.have) or 0) end
    if a.complete then sum = sum + 1000 end
    if last[id] and sum > last[id] then R.Progress(id) end
    last[id] = sum
  end
end

local f = CreateFrame("Frame")
f:RegisterEvent("QUEST_ACCEPTED")
f:RegisterEvent("QUEST_TURNED_IN")
f:SetScript("OnEvent", function(_, event, a1, a2)
  if not (SousouPathDB and SousouPathDB.share ~= false) then return end
  if event == "QUEST_ACCEPTED" then
    pcall(R.Accepted, type(a2) == "number" and a2 or a1)
  elseif event == "QUEST_TURNED_IN" then
    pcall(R.TurnedIn, a1)
  end
end)
