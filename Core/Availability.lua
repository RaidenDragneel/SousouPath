local ADDON, OFA = ...
-- Is the quest really offered? The database cannot know everything (an NPC that appears only sometimes, a step it
-- does not list). So the addon checks in the game, for every quest, at every level:
--   * you are at the quest giver of the step and he is not there (no nameplate with his name around you for a
--     while), or he is there but does not offer the quest: a popup offers to skip it (it leaves the route);
--   * something you did unlocks quests the route did not count on (a reputation tier, a quest turned in outside
--     the route): a popup offers to recalculate the route.
local A = {}
OFA.Availability = A
local Tr = OFA.T

local AT_YD = 25          -- you are at the pickup spot
local WAIT_SEC = 12       -- ... for this long, out of combat, and nobody with the giver's name is around
local asked = {}          -- quests already asked about this session (one popup per quest)

local function secret(v) return issecretvalue and issecretvalue(v) end

-- the pickup the route expects now (the first step not done), with its quest
local function currentPickup()
  local plan = OFA.plan
  local s = plan and plan.steps and plan.steps[1]
  if not (s and s.kind == "pickup" and s.q) then return nil end
  local q = OFA.Data.quests[s.q]
  if not (q and q.P and q.s and q.s.n) or q.s.drop then return nil end
  return q
end

-- a unit with this name has a nameplate now (friendly NPC nameplates are on near the NPC of the step: Marks)
local function nameplateOf(name)
  if not (C_NamePlate and C_NamePlate.GetNamePlates) then return nil end
  for _, plate in ipairs(C_NamePlate.GetNamePlates() or {}) do
    local unit = plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit)
    local ok, n = pcall(UnitName, unit)
    if ok and n and not secret(n) and n == name then return true end
  end
  return false
end

-- the popup: StaticPopup when the game has it, a chat line otherwise
local function ask(key, text, yes, onYes)
  if StaticPopupDialogs and StaticPopup_Show then
    StaticPopupDialogs["SOUSOUPATH_" .. key] = {
      text = text, button1 = yes, button2 = Tr("Not now"), OnAccept = onYes,
      timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
    }
    StaticPopup_Show("SOUSOUPATH_" .. key)
  else
    OFA.Say(text)
  end
end

-- leave the quest out of the route (like the Skip button, but saved) and plan again
function A.Skip(q, why)
  if OFA.Recorder then pcall(OFA.Recorder.Missing, q.id, why) end
  SousouPathDB.ignored = SousouPathDB.ignored or {}
  SousouPathDB.ignored[q.id] = true
  OFA.Say(string.format(Tr("\"%s\" left out of the route (Options: \"Restore ignored quests and dungeons\" brings it back)"), q.name))
  OFA.RequestRecompute(0.2)
end

local function askSkip(q, why, code)
  if asked[q.id] then return end
  asked[q.id] = true
  ask("SKIP", string.format(why, q.s.n, q.name) .. "\n\n" .. Tr("Skip it?"), Tr("Skip"), function() A.Skip(q, code) end)
end

-- every second: at the pickup spot, the giver is not there
local waitQ, waitT = nil, 0
function A.Tick(now)
  local q = currentPickup()
  local pos = OFA.GetPlayerPos and OFA.GetPlayerPos()
  -- only an NPC (objects have no nameplate) and only with the markers on (they turn friendly nameplates on);
  -- never indoors: a giver on another floor (a crypt, a tower, an inn) has no nameplate though he is there
  local npc = q and OFA.NpcIds and OFA.NpcIds[q.s.nEN or q.s.n] ~= nil
  local inCombat = UnitAffectingCombat and UnitAffectingCombat("player")
  local indoors = IsIndoors and IsIndoors()
  if not (q and npc and pos and SousouPathDB.marks ~= false and not inCombat and not indoors and not asked[q.id]
      and pos.z == q.P.z and OFA.Router.dist(pos, q.P) <= AT_YD) then
    waitQ = nil
    return
  end
  if nameplateOf(q.s.n) then waitQ = nil; return end
  if waitQ ~= q.id then waitQ, waitT = q.id, now; return end
  if now - waitT >= WAIT_SEC then
    askSkip(q, Tr("%s is not here: \"%s\" is not offered now (he may appear only sometimes, or something is needed first)."), "A")
  end
end

-- talking to an NPC: is the quest of the step among those he offers?
function A.OnTalk(event)
  local q = currentPickup()
  if not q then return end
  local who = UnitName and UnitName("npc")
  if not who or secret(who) or who ~= q.s.n then return end
  if event == "QUEST_DETAIL" then return end                 -- he is offering a quest right now
  local offered = false
  if event == "GOSSIP_SHOW" and C_GossipInfo and C_GossipInfo.GetAvailableQuests then
    for _, info in ipairs(C_GossipInfo.GetAvailableQuests() or {}) do
      if info.questID == q.id or info.title == q.name then offered = true end
    end
  elseif event == "QUEST_GREETING" and GetNumAvailableQuests and GetAvailableTitle then
    for i = 1, GetNumAvailableQuests() do if GetAvailableTitle(i) == q.name then offered = true end end
  else
    return
  end
  if not offered then askSkip(q, Tr("%s does not offer \"%s\" yet: something is needed first."), "N") end
end

-- quests the route did not count on, unlocked now: a reputation tier, or a quest turned in outside the route
local function routeHas()
  local t = {}
  local r = OFA.Route and OFA.Route.Get()
  for _, rec in ipairs((r and r.steps) or {}) do if rec[2] then t[rec[2]] = true end end
  return t
end
function A.Unlocked(test)
  local ctx = OFA.ctx
  if not (ctx and OFA.Route and OFA.Route.Get()) then return 0 end
  local R = OFA.Router
  local inRoute = routeHas()
  local sim = { lvl = ctx.level, completed = ctx.completed, active = ctx.active, rep = ctx.rep, dropped = {} }
  local n = 0
  for _, q in ipairs(R.all or {}) do
    if not inRoute[q.id] and test(q) and R.eligible(q, ctx, sim) then n = n + 1 end
  end
  return n
end
local function askRecalc(n, why)
  if n <= 0 then return end
  ask("RECALC", string.format(why, n) .. "\n\n" .. Tr("Recalculate the route?"), Tr("Recalculate"),
    function() OFA.Route.Rebuild(Tr("new quests available")) end)
end
function A.OnTurnIn(questID)
  if routeHas()[questID] then return end
  askRecalc(A.Unlocked(function(q)
    for _, p in ipairs(q.pre or {}) do if p == questID then return true end end
    for _, p in ipairs(q.preAll or {}) do if p == questID then return true end end
    return false
  end), Tr("The quest you turned in unlocks %d quests in your zones."))
end
local lastRep
function A.OnReputation(rep)
  local old = lastRep
  lastRep = rep
  if not old then return end
  askRecalc(A.Unlocked(function(q)
    local m = q.minRep
    return m and (old[m[1]] or 0) < m[2] and (rep[m[1]] or 0) >= m[2]
  end), Tr("Your reputation unlocks %d quests in your zones."))
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function(_, event, ...)
  if event == "PLAYER_LOGIN" then
    for _, e in ipairs({ "GOSSIP_SHOW", "QUEST_GREETING", "QUEST_TURNED_IN", "UPDATE_FACTION" }) do f:RegisterEvent(e) end
    if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(1, function() pcall(A.Tick, GetTime()) end) end
    if OFA.ReadReputation then lastRep = OFA.ReadReputation() end
  elseif event == "GOSSIP_SHOW" or event == "QUEST_GREETING" then
    pcall(A.OnTalk, event)
  elseif event == "QUEST_TURNED_IN" then
    local id = ...
    -- after the log and the context are updated
    if C_Timer then C_Timer.After(2, function() pcall(A.OnTurnIn, id) end) end
  elseif event == "UPDATE_FACTION" and OFA.ReadReputation then
    if C_Timer then C_Timer.After(2, function() pcall(A.OnReputation, OFA.ReadReputation()) end) end
  end
end)
