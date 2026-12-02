local ADDON, OFA = ...
-- The addon learns from how you play (saved per character, nothing sent anywhere):
--   * XP from mobs: how much XP you get from killing, compared with the XP of your quests. The route uses it to know
--     when you level up (until learned: 0.8, mobs give 80% of the quest XP). Rested XP is left out (it doubles kills);
--   * your pace on the route: real time / route time, measured each session (Guide.RouteFactor) and kept across
--     sessions. The times shown (wizard, box, window) use it until the pace of the session is measured.
local L = {}
OFA.Learn = L

local MIN_QUEST_XP = 30000     -- quest XP seen before the mob share is used
local KEEP_XP = 400000         -- older data weighs less: above this, the sums are halved
local DEFAULT_MOB = 0.8

local function db()
  if not SousouPathCharDB then return nil end
  SousouPathCharDB.learn = SousouPathCharDB.learn or { q = 0, o = 0 }
  return SousouPathCharDB.learn
end

-- the XP of a quest you just turned in (QUEST_TURNED_IN), to tell it apart from the XP of kills
-- (the two events can come in either order: a gain counted as kills just before is moved back to the quest)
local questXP, questAt = 0, -10
local lastOther, lastOtherAt = 0, -10
function L.OnTurnIn(xp, now)
  if type(xp) ~= "number" or xp <= 0 then return end
  local d = db()
  if d and lastOther > 0 and now - lastOtherAt <= 3 then
    local m = math.min(lastOther, xp)
    d.o, d.q, lastOther, xp = d.o - m, d.q + m, lastOther - m, xp - m
  end
  if xp > 0 then questXP, questAt = questXP + xp, now end
end

-- every XP gain (Main.OnXP): quest XP if it comes with a turn-in, otherwise kills (and exploring)
function L.OnXP(gained, now, rested)
  local d = db()
  if not d or gained <= 0 then return end
  if questXP > 0 and now - questAt <= 3 then
    local q = math.min(gained, questXP)
    questXP = questXP - q
    d.q = d.q + q
    gained = gained - q
  end
  if gained > 0 and not rested then d.o = d.o + gained; lastOther, lastOtherAt = gained, now end
  if d.q > KEEP_XP then d.q, d.o = d.q / 2, d.o / 2 end
end

-- XP from mobs as a share of quest XP (nil until there is enough data)
function L.MobFactor()
  local d = db()
  if not d or d.q < MIN_QUEST_XP then return nil end
  return math.max(0.2, math.min(2, d.o / d.q))
end
-- the value the route builder uses (Simulate): learned, or the default
function L.Apply()
  OFA.Router.MOB_XP_FACTOR = L.MobFactor() or DEFAULT_MOB
end

-- your pace on the route, kept across sessions (a weighted average: the last sessions count more). The pace of
-- this session is noted now and then; it counts once, at the next login
function L.NotePace(now)
  local d = db()
  local f = d and OFA.Guide.RouteFactor and OFA.Guide.RouteFactor(now)
  if f then d.sess = f end
end
function L.FoldPace()
  local d = db()
  if not (d and d.sess) then return end
  d.pace = d.pace and (0.7 * d.pace + 0.3 * d.sess) or d.sess
  d.np, d.sess = (d.np or 0) + 1, nil
end
function L.Pace()
  local d = db()
  if not (d and d.pace and (d.np or 0) >= 2) then return nil end
  return math.max(0.6, math.min(2.5, d.pace))
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function(_, event, ...)
  if event == "PLAYER_LOGIN" then
    f:RegisterEvent("QUEST_TURNED_IN")
    f:RegisterEvent("PLAYER_LOGOUT")
    L.FoldPace()
    L.Apply()
    -- the pace of this session, noted every 5 minutes (a crash does not lose it)
    if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(300, function() pcall(L.NotePace, GetTime()) end) end
  elseif event == "QUEST_TURNED_IN" then
    local _, xp = ...
    L.OnTurnIn(xp, GetTime and GetTime() or 0)
  elseif event == "PLAYER_LOGOUT" then
    pcall(L.NotePace, GetTime and GetTime() or 0)
  end
end)
