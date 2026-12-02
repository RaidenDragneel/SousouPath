local ADDON, OFA = ...
-- Sharing the quest facts (Core/Recorder.lua) with the other SousouPath players, in the background.
-- WoW: Forever does not deliver addon messages in custom chat channels, so players find each other directly:
--   * a hidden "hello" to the players you come across (you target or mouse over them, see their nameplate, they
--     talk near you or you group with them): one every 20 seconds at most, 60 a day, never twice the same name.
--     Addon whispers show nothing in the chat; only SousouPath answers. The group and the guild get one message.
--   * players who answer go in your contacts; contacts swap their contacts, so meeting one player connects you to
--     the ones he knows. A contact silent for 3 weeks is dropped.
--   * each player's records are one report (random code, version). Two contacts compare a short summary; when it
--     differs they swap the list of reports they hold and ask for the ones they miss. Reports are passed on, so the
--     data reaches players who were never online together.
--   * one message per second at most, nothing in combat or in instances. "No player named ..." for a contact who
--     is offline is hidden.
-- What is received is checked strictly (Community.Decode) and never run as code. /sp share: status, on, off.
local S = {}
OFA.Sync = S
local Tr = OFA.T

local PREFIX = "SousouPath"
local HELLO_EVERY, HELLO_DAY = 20, 60
local SWAP_EVERY = 600          -- seconds between two swaps with the same contact
local GROUP_EVERY = 1200
local DROP_DAYS = 21
local MAX_REPORTS = 200
local PART = 200                -- characters of report per message

local queue, qset = {}, {}
local lastHello, helloQueue = -100, {}
local parts = {}                -- incoming reports in pieces: [sender..cid] = { ver, total, got, [i] = text }
local lastSwap = {}
local sentTo = {}               -- names whispered recently (to hide "No player named")

local function now() return GetTime and GetTime() or 0 end
local function day() return math.floor((time and time() or 0) / 86400) end
local function db()
  if not SousouPathDB then return nil end
  local s = SousouPathDB.sync
  if type(s) ~= "table" then s = {}; SousouPathDB.sync = s end
  s.contacts, s.met, s.reports = s.contacts or {}, s.met or {}, s.reports or {}
  return s
end
function S.On() return SousouPathDB and SousouPathDB.share ~= false end
local function me()
  local n = UnitName and UnitName("player")
  return n
end
local function clean(name)
  if type(name) ~= "string" or (issecretvalue and issecretvalue(name)) then return nil end
  name = name:gsub("%-.*$", "")
  if name == "" or name == me() or #name > 24 or name:find("[%s%p]") then return nil end
  return name
end

---------------------------------------------------------------- sending
function S.Send(msg, channel, target)
  if #msg > 250 then return end
  local key = channel .. (target or "") .. msg
  if qset[key] then return end
  qset[key] = true
  queue[#queue + 1] = { msg, channel, target, key }
end
local function blocked()
  if UnitAffectingCombat and UnitAffectingCombat("player") then return true end
  if IsInInstance then local inside = IsInInstance(); if inside then return true end end
  return false
end
function S.Pump()
  if #queue == 0 or blocked() or not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return end
  local m = table.remove(queue, 1)
  qset[m[4]] = nil
  if m[2] == "WHISPER" then sentTo[m[3]] = now() end
  pcall(C_ChatInfo.SendAddonMessage, PREFIX, m[1], m[2], m[3])
end

---------------------------------------------------------------- what I hold
local function myReport()
  local c = OFA.Recorder and OFA.Recorder.DB()
  if not c then return nil end
  local s = db()
  local r = s.reports[c.id]
  if not r or r.v ~= c.v then
    s.reports[c.id] = { v = c.v, d = OFA.Community.Encode(c.q), at = day() }
  end
  return c.id
end
function S.Summary()
  myReport()
  local n, sum = 0, 0
  for cid, r in pairs(db().reports) do
    n = n + 1
    for i = 1, #cid do sum = (sum + cid:byte(i) * i * (r.v % 9973)) % 2147483647 end
  end
  return n .. ":" .. sum
end
local function index()
  local t = {}
  for cid, r in pairs(db().reports) do t[#t + 1] = cid .. "." .. r.v end
  table.sort(t)
  return t
end

---------------------------------------------------------------- contacts
local function addContact(name)
  local s = db()
  s.contacts[name] = s.contacts[name] or {}
  s.contacts[name].seen = day()
end
function S.Hello(name, now_)
  name = clean(name)
  local s = db()
  if not (name and s and S.On()) or s.contacts[name] or s.met[name] then return end
  s.metDay = s.metDay or {}
  local d = day()
  if (s.metDay[d] or 0) >= HELLO_DAY then return end
  helloQueue[#helloQueue + 1] = name
end
local function helloTick(t)
  if #helloQueue == 0 or t - lastHello < HELLO_EVERY then return end
  local name = table.remove(helloQueue, 1)
  local s = db()
  if s.met[name] or s.contacts[name] then return end
  s.met[name] = day()
  s.metDay = s.metDay or {}
  s.metDay[day()] = (s.metDay[day()] or 0) + 1
  lastHello = t
  S.Send("H:" .. OFA.VERSION, "WHISPER", name)
end
local function swapWith(name, t)
  if lastSwap[name] and t - lastSwap[name] < SWAP_EVERY then return end
  lastSwap[name] = t
  S.Send("S:" .. S.Summary(), "WHISPER", name)
end

---------------------------------------------------------------- receiving
local function sendReport(cid, to)
  local r = db().reports[cid]
  if not r then return end
  local d = r.d or ""
  local total = math.max(1, math.ceil(#d / PART))
  for i = 1, total do
    S.Send(string.format("R:%s:%d:%d:%d:%s", cid, r.v, i, total, d:sub((i - 1) * PART + 1, i * PART)), "WHISPER", to)
  end
end
local function gotReport(from, cid, ver, i, total, text)
  local key = from .. cid
  local p = parts[key]
  if not p or p.ver ~= ver or p.total ~= total then p = { ver = ver, total = total, got = 0 }; parts[key] = p end
  if not p[i] then p[i] = text; p.got = p.got + 1 end
  if p.got < total then return end
  parts[key] = nil
  local d = table.concat(p, "", 1, total)
  if not OFA.Community.Decode(d) then return end            -- not valid: dropped
  local s = db()
  local old = s.reports[cid]
  if old and old.v >= ver then return end
  local own = OFA.Recorder and OFA.Recorder.DB()
  if own and cid == own.id then return end
  s.reports[cid] = { v = ver, d = d, at = day() }
  -- keep the newest MAX_REPORTS
  local n, oldest, ok = 0, nil, nil
  for k, r in pairs(s.reports) do
    n = n + 1
    if not oldest or r.at < oldest then oldest, ok = r.at, k end
  end
  if n > MAX_REPORTS and ok then s.reports[ok] = nil end
  S.dirty = true
  S.received = (S.received or 0) + 1
end

function S.OnMessage(prefix, msg, channel, sender)
  if prefix ~= PREFIX or type(msg) ~= "string" or (issecretvalue and issecretvalue(msg)) then return end
  local from = clean(sender)
  if not from or not S.On() then return end
  local kind, rest = msg:match("^(%u):(.*)$")
  if not kind then return end
  local t = now()
  if kind == "H" or kind == "W" then
    addContact(from)
    if OFA.Version then OFA.Version.OnMessage(PREFIX, "V:" .. rest, channel, sender) end
    if kind == "H" then S.Send("W:" .. OFA.VERSION, "WHISPER", from) end
    swapWith(from, t)
  elseif kind == "S" then
    addContact(from)
    if rest ~= S.Summary() then
      local idx = index()
      local chunk = {}
      local function flush()
        if #chunk > 0 then S.Send("I:" .. table.concat(chunk, ","), "WHISPER", from); chunk = {} end
      end
      for _, e in ipairs(idx) do
        chunk[#chunk + 1] = e
        if #table.concat(chunk, ",") > 220 then table.remove(chunk); flush(); chunk[1] = e end
      end
      flush()
      -- and the contacts, so the other player meets the players I know
      local names = {}
      for n in pairs(db().contacts) do if n ~= from then names[#names + 1] = n end end
      table.sort(names)
      local line = {}
      for _, n in ipairs(names) do
        line[#line + 1] = n
        if #table.concat(line, ",") > 220 then table.remove(line); S.Send("A:" .. table.concat(line, ","), "WHISPER", from); line = { n } end
      end
      if #line > 0 then S.Send("A:" .. table.concat(line, ","), "WHISPER", from) end
      if not lastSwap[from] or t - lastSwap[from] >= SWAP_EVERY then swapWith(from, t) end
    end
  elseif kind == "I" then
    local s = db()
    for cid, v in rest:gmatch("(%w+)%.(%d+)") do
      v = tonumber(v)
      local r = s.reports[cid]
      if #cid <= 12 and v and (not r or r.v < v) then S.Send("G:" .. cid, "WHISPER", from) end
    end
  elseif kind == "G" then
    if rest:match("^%w+$") then sendReport(rest, from) end
  elseif kind == "R" then
    local cid, ver, i, total, text = rest:match("^(%w+):(%d+):(%d+):(%d+):(.*)$")
    ver, i, total = tonumber(ver), tonumber(i), tonumber(total)
    if cid and #cid <= 12 and ver and i and total and total <= 400 and i >= 1 and i <= total then
      gotReport(from, cid, ver, i, total, text)
    end
  elseif kind == "A" then
    for n in rest:gmatch("[^,]+") do S.Hello(n) end
  end
end

---------------------------------------------------------------- housekeeping
function S.Tick(t)
  if not S.On() then return end
  S.Pump()
  helloTick(t)
  local s = db()
  -- the group and the guild: one hello now and then
  if not S.lastGroup or t - S.lastGroup >= GROUP_EVERY then
    S.lastGroup = t
    if IsInGuild and IsInGuild() then S.Send("H:" .. OFA.VERSION, "GUILD") end
    if IsInRaid and IsInRaid() then S.Send("H:" .. OFA.VERSION, "RAID")
    elseif IsInGroup and IsInGroup() then S.Send("H:" .. OFA.VERSION, "PARTY") end
  end
  -- a contact to swap with, now and then; contacts silent for 3 weeks are dropped
  if not S.lastContact or t - S.lastContact >= 60 then
    S.lastContact = t
    local d = day()
    for n, c in pairs(s.contacts) do
      if d - (c.seen or d) > DROP_DAYS then s.contacts[n] = nil
      elseif not lastSwap[n] or t - lastSwap[n] >= SWAP_EVERY then swapWith(n, t); break end
    end
  end
  -- new reports: the corrections are worked out again (not while a route is being built)
  if S.dirty and not (OFA.Route and OFA.Route.building) then
    S.dirty = false
    if OFA.Community then pcall(OFA.Community.Refresh) end
  end
end

-- "Share data" pressed: your report goes out now to every contact, the group and the guild (not only now and then)
function S.PushNow()
  if not S.On() then return 0 end
  local s, t, n = db(), now(), 0
  myReport()
  for name in pairs(s.contacts) do
    lastSwap[name] = nil
    swapWith(name, t)
    n = n + 1
  end
  S.lastGroup = nil
  return n
end

function S.Status()
  local s = db()
  local nc, nr = 0, 0
  for _ in pairs(s.contacts) do nc = nc + 1 end
  for _ in pairs(s.reports) do nr = nr + 1 end
  return nc, nr, (OFA.Community and OFA.Community.applied) or 0
end

---------------------------------------------------------------- events
local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function(_, event, a1, a2, a3, a4)
  if event == "PLAYER_LOGIN" then
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then C_ChatInfo.RegisterAddonMessagePrefix(PREFIX) end
    for _, e in ipairs({ "CHAT_MSG_ADDON", "PLAYER_TARGET_CHANGED", "UPDATE_MOUSEOVER_UNIT", "NAME_PLATE_UNIT_ADDED",
      "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_CHANNEL" }) do f:RegisterEvent(e) end
    if ChatFrame_AddMessageEventFilter then
      -- "No player named X is currently playing." for a contact we whispered: hidden
      ChatFrame_AddMessageEventFilter("CHAT_MSG_SYSTEM", function(_, _, msg)
        if type(msg) ~= "string" or (issecretvalue and issecretvalue(msg)) then return false end
        for n, at in pairs(sentTo) do
          if now() - at < 5 and msg:find(n, 1, true) and ERR_CHAT_PLAYER_NOT_FOUND_S and msg == ERR_CHAT_PLAYER_NOT_FOUND_S:format(n) then return true end
        end
        return false
      end)
    end
    if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(1, function() pcall(S.Tick, now()) end) end
    if OFA.Community then pcall(OFA.Community.Refresh) end
  elseif event == "CHAT_MSG_ADDON" then
    pcall(S.OnMessage, a1, a2, a3, a4)
  elseif event == "PLAYER_TARGET_CHANGED" or event == "UPDATE_MOUSEOVER_UNIT" or event == "NAME_PLATE_UNIT_ADDED" then
    local unit = event == "PLAYER_TARGET_CHANGED" and "target" or (event == "UPDATE_MOUSEOVER_UNIT" and "mouseover" or a1)
    local ok, isPlayer = pcall(UnitIsPlayer, unit)
    if not (ok and isPlayer) or (issecretvalue and issecretvalue(isPlayer)) then return end
    local ok2, same = pcall(UnitIsFriend, "player", unit)
    if not (ok2 and same) or (issecretvalue and issecretvalue(same)) then return end
    local ok3, name = pcall(UnitName, unit)
    if ok3 then S.Hello(name) end
  elseif event == "CHAT_MSG_SAY" or event == "CHAT_MSG_YELL" or event == "CHAT_MSG_CHANNEL" then
    S.Hello(a2)
  end
end)
