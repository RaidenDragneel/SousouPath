local ADDON, OFA = ...
local Tr = OFA.T
SousouPath = OFA                       -- reachable from /dump SousouPath
local U = OFA.Util

local DEFAULTS = {
  dungeons = true,                    -- dungeon quests inside the route
  ignored = {},
  ignoredDungeons = {},
  allowElite = false,
  waypoint = false,                   -- Blizzard map pin on the current step (off: the arrow + radar guide you)
  arrow = true,
  useItem = true,                     -- button next to the box to use the quest item of the current step
  shown = true,
  locked = false,                     -- prevents dragging the box and the arrow
  minimap = { hide = false, angle = 215 },
  pins = { map = true, minimap = true, route = true },
  autoZones = true,                   -- widens the zones by itself when quests run out
  skin = "A",                         -- box style: A Grimoire, B Classic WoW, C Minimal glass
}

local function say(msg)
  print("|cff33ff99SousouPath|r: " .. tostring(msg))
end
OFA.Say = say

---------------------------------------------------------------- game state
local function safe(fn, ...)
  if not fn then return nil end
  local ok, a, b, c = pcall(fn, ...)
  if ok then return a, b, c end
  return nil
end

local function GetPlayerPos()
  if not (C_Map and C_Map.GetBestMapForUnit) then return nil end
  local ui = C_Map.GetBestMapForUnit("player")
  if not ui then return nil end
  local z = OFA.uiToZone and OFA.uiToZone[ui]
  -- a cave, a building or a district with its own map: use the zone it belongs to (parent maps)
  local guard = 0
  while not z and C_Map.GetMapInfo and guard < 4 do
    local info = safe(C_Map.GetMapInfo, ui)
    local parent = type(info) == "table" and info.parentMapID
    if not parent or parent == 0 then break end
    ui, guard = parent, guard + 1
    z = OFA.uiToZone and OFA.uiToZone[ui]
  end
  if not z then return nil, ui end
  local p = C_Map.GetPlayerMapPosition(ui, "player")
  if not p then return nil, ui end
  local x, y = p:GetXY()
  if not x or (issecretvalue and (issecretvalue(x) or issecretvalue(y))) then return nil, ui end
  return { z = z, x = x * 100, y = y * 100 }, ui
end
OFA.GetPlayerPos = GetPlayerPos

-- flight points you know: the game tells it only on the flight master's map, so they are read there (each time you
-- open it, for that continent) and saved per character. Until then the route guesses them from your quests.
local function zoneOfTaxi(mapID, x, y, name)
  if mapID and x and C_Map and C_Map.GetMapInfoAtPosition then
    local info, guard = safe(C_Map.GetMapInfoAtPosition, mapID, x, y), 0
    while type(info) == "table" and guard < 5 do                -- a sub-area: walk up to its zone
      local z = OFA.uiToZone and OFA.uiToZone[info.mapID]
      if z then return z end
      info = info.parentMapID and C_Map.GetMapInfo and safe(C_Map.GetMapInfo, info.parentMapID) or nil
      guard = guard + 1
    end
  end
  -- "Sentinel Hill, Westfall": the zone is after the comma (sometimes shortened: "Redridge", "Stranglethorn")
  local tail = name and name:match(",%s*(.-)%s*$")
  if tail and tail ~= "" then
    for z, Z in pairs(OFA.Zones) do
      if Z.name == tail then return z end
    end
    for z, Z in pairs(OFA.Zones) do
      if Z.name:sub(1, #tail) == tail or Z.name:find(tail, 1, true) then return z end
    end
  end
  return nil
end

function OFA.ReadFlights()
  local CDB = SousouPathCharDB
  if not CDB then return 0 end
  local found = {}
  local mapID = GetTaxiMapID and safe(GetTaxiMapID)
  local nodes = mapID and C_TaxiMap and C_TaxiMap.GetAllTaxiNodes and safe(C_TaxiMap.GetAllTaxiNodes, mapID)
  if type(nodes) == "table" then
    local unreachable = (Enum and Enum.FlightPathState and Enum.FlightPathState.Unreachable) or 2
    for _, n in ipairs(nodes) do
      if n.state ~= unreachable then
        found[#found + 1] = zoneOfTaxi(mapID, n.position and n.position.x, n.position and n.position.y, n.name) or false
      end
    end
  elseif NumTaxiNodes and TaxiNodeGetType and TaxiNodeName then
    for i = 1, safe(NumTaxiNodes) or 0 do
      local kind = safe(TaxiNodeGetType, i)
      if kind == "CURRENT" or kind == "REACHABLE" then found[#found + 1] = zoneOfTaxi(nil, nil, nil, safe(TaxiNodeName, i)) or false end
    end
  else
    return 0
  end
  CDB.flights = CDB.flights or {}
  local new, newSet = 0, {}
  for _, z in ipairs(found) do
    if z and not CDB.flights[z] then CDB.flights[z] = true; new = new + 1; newSet[z] = true end
  end
  CDB.flightsRead = true
  -- flights the route you follow did not count on: suggest a recalculation (once, until the route is rebuilt)
  if new > 0 and OFA.Route and OFA.ctx then
    local names = OFA.Route.NewFlights(OFA.ctx, newSet)
    if #names > 0 then
      OFA.flightsNew = OFA.flightsNew or {}
      for _, n in ipairs(names) do OFA.flightsNew[#OFA.flightsNew + 1] = n end
      say(string.format(Tr("new flight points the route did not count on: %s. Recalculate the route to use them (window button or /sp replan)."),
        table.concat(names, ", ")))
    end
  end
  return new
end

local function GetCompleted()
  local set = {}
  if C_QuestLog and C_QuestLog.GetAllCompletedQuestIDs then
    local ids = safe(C_QuestLog.GetAllCompletedQuestIDs)
    if ids then for _, id in ipairs(ids) do set[id] = true end end
  end
  if next(set) == nil and GetQuestsCompleted then
    local t = safe(GetQuestsCompleted)
    if t then for id, v in pairs(t) do if v then set[id] = true end end end
  end
  return set
end

local function GetObjectives(id)
  if not (C_QuestLog and C_QuestLog.GetQuestObjectives) then return nil end
  local ok, objs = pcall(C_QuestLog.GetQuestObjectives, id)
  if not ok or type(objs) ~= "table" then return nil end
  local out = {}
  for _, o in ipairs(objs) do
    out[#out + 1] = { text = o.text, type = o.type, done = o.finished and true or false, have = o.numFulfilled, need = o.numRequired }
  end
  return out
end

local function GetActive()
  local active, override, unknown = {}, {}, 0
  if not (C_QuestLog and C_QuestLog.GetNumQuestLogEntries) then return active, override, 0 end
  local n = C_QuestLog.GetNumQuestLogEntries() or 0
  for i = 1, n do
    local info = C_QuestLog.GetInfo(i)
    if info and not info.isHeader and not info.isHidden and info.questID then
      local id = info.questID
      local complete = safe(C_QuestLog.IsComplete, id) and true or false
      active[id] = { complete = complete, title = info.title, level = info.level, objectives = complete and nil or GetObjectives(id) }
      local xp = safe(GetQuestLogRewardXP, id)
      if xp and xp > 0 then override[id] = xp end
      if not OFA.Data.quests[id] then unknown = unknown + 1 end
    end
  end
  return active, override, unknown
end

function OFA.BuildContext()
  local DB = SousouPathDB
  local ctx = {}
  ctx.level = UnitLevel("player") or 1
  ctx.xp = UnitXP("player") or 0
  ctx.xpMax = UnitXPMax("player")
  local raceID = OFA.RaceID()
  local _, _, classID = UnitClass("player")
  local faction = OFA.PlayerFaction or OFA.RaceFaction[raceID or 0] or "A"
  ctx.faction = faction
  ctx.raceBit = OFA.RaceBit(raceID, faction)
  ctx.classBit = 2 ^ ((classID or 1) - 1)
  ctx.classID = classID
  -- level of your last visit to the class trainer (the route plans the next one from there)
  local tl = SousouPathCharDB and SousouPathCharDB.trainedAt
  ctx.trainedAt = (type(tl) == "number" and tl <= (ctx.level or 1)) and tl or nil
  ctx.pos = GetPlayerPos()
  ctx.zones = DB.zones
  -- ignored quests: the saved ones + those skipped this session (Skip button)
  local ign = {}
  for k, v in pairs(DB.ignored) do ign[k] = v end
  for k, v in pairs(OFA.sessionSkip) do ign[k] = v end
  ctx.ignored = ign
  ctx.ignoredDungeons = DB.ignoredDungeons
  ctx.profile = OFA.Profiles.route
  ctx.dungeons = DB.dungeons ~= false
  ctx.allowElite = DB.allowElite
  ctx.greenRange = safe(GetQuestGreenRange, "player")
  ctx.completed = GetCompleted()
  -- zones you have been to (flight points you probably know): where your completed quests were, and where you are
  ctx.known = {}
  for id in pairs(ctx.completed) do
    local q = OFA.Data.quests[id]
    if q then
      if q.P then ctx.known[q.P.z] = true end
      if q.F then ctx.known[q.F.z] = true end
    end
  end
  if ctx.pos then ctx.known[ctx.pos.z] = true end
  for z in pairs((SousouPathCharDB and SousouPathCharDB.flights) or {}) do ctx.known[z] = true end    -- read at flight masters
  -- Hearthstone: seconds until it is ready (the route builder uses it only after it sets the stone itself)
  if GetItemCooldown then
    local start, dur = safe(GetItemCooldown, OFA.Hearth and OFA.Hearth.ITEM or 6948)
    if type(start) == "number" and type(dur) == "number" and start > 0 and dur > 0 and GetTime then
      ctx.hearthReadyIn = math.max(0, start + dur - GetTime())
    end
  end
  ctx.active, ctx.xpOverride, ctx.unknown = GetActive()
  if OFA.Recorder and SousouPathDB.share ~= false then pcall(OFA.Recorder.ScanLog, ctx.active) end
  ctx.dropped = OFA.Route and OFA.Route.Dropped(ctx) or nil
  ctx.rep, ctx.items = OFA.ReadReputation(), OFA.ReadMaterials()
  -- quest log slots: the limit of the game and how many are taken (quests outside the database count too)
  local maxq
  if C_QuestLog and C_QuestLog.GetMaxNumQuestsCanAccept then maxq = safe(C_QuestLog.GetMaxNumQuestsCanAccept) end
  ctx.logMax = (type(maxq) == "number" and maxq > 0) and maxq or (MAX_QUESTS or 20)
  ctx.logUsed = U.count(ctx.active)          -- every quest of the log (those outside the database are in it too)
  return ctx
end

-- reputation with the factions some quests need (Blizzard bar value: 0 neutral, 3000 friendly, ...)
function OFA.ReadReputation()
  local rep = {}
  for f in pairs(OFA.Router.repFactions or {}) do
    local v
    if C_Reputation and C_Reputation.GetFactionDataByID then
      local ok, d = pcall(C_Reputation.GetFactionDataByID, f)
      if ok and type(d) == "table" and d.name then v = d.currentStanding end
    end
    if v == nil and GetFactionInfoByID then
      local ok, name, _, _, _, _, barValue = pcall(GetFactionInfoByID, f)
      if ok and name and type(barValue) == "number" then v = barValue end
    end
    rep[f] = v                                     -- nil: faction not met yet (neutral)
  end
  return rep
end

-- materials some quests need (crafted, auction house, fishing): how many you have (bags + bank)
function OFA.ReadMaterials()
  local have = {}
  local count = (C_Item and C_Item.GetItemCount) or GetItemCount
  if not count then return have end
  for id in pairs(OFA.Router.matItems or {}) do
    local ok, n = pcall(count, id, true)
    if ok and type(n) == "number" and n > 0 then have[id] = n end
  end
  return have
end

local function matSignature(items)
  local t = {}
  for id, n in pairs(items or {}) do t[#t + 1] = id .. ":" .. n end
  table.sort(t)
  return table.concat(t, ",")
end

---------------------------------------------------------------- recompute
OFA.sessionSkip = {}

-- log fingerprint: which quests are there and whether they are complete (counters don't matter: they don't change the route)
local function logSignature(ctx)
  local ids = {}
  for id, a in pairs(ctx.active) do ids[#ids + 1] = id * 2 + (a.complete and 1 or 0) end
  table.sort(ids)
  local n = 0
  for _ in pairs(ctx.completed) do n = n + 1 end
  return table.concat(ids, ",") .. "|" .. n .. "|" .. ctx.level
end
OFA.logSignature = logSignature
local errorShown = false
function OFA.Recompute()
  if not SousouPathDB then return end
  local ctx = OFA.BuildContext()
  local t0 = debugprofilestop and debugprofilestop() or 0
  -- the saved route (rebuilt in the background only when needed); a live plan only while there is no route yet
  local okR, building = pcall(OFA.Route.Check, ctx)
  if not okR then OFA.lastError = building end
  local ok, plan = pcall(OFA.Route.View, ctx)
  if ok and not plan then ok, plan = pcall(OFA.ZonePicker.PlanAuto, ctx, 30, SousouPathDB.autoZones ~= false) end
  if not ok then
    OFA.lastError = plan
    if not errorShown then errorShown = true; say(Tr("planner error: ") .. tostring(plan)) end
    return
  end
  local ok2, sug = pcall(OFA.Advisor.Suggest, ctx)
  OFA.ctx, OFA.plan, OFA.suggestion = ctx, plan, ok2 and sug or nil
  OFA.Guide.NoteRoute(GetTime and GetTime() or 0, plan)
  OFA.lastSig = logSignature(ctx)
  pcall(OFA.Guide.Update, ctx, plan)
  OFA.planMs = (debugprofilestop and (debugprofilestop() - t0)) or 0
  local okp, pins = pcall(OFA.Pins.Compute, ctx, plan)
  OFA.pinsData = okp and pins or {}
  if not okp then OFA.lastError = pins end
  if OFA.MapPins then pcall(OFA.MapPins.Refresh) end
  if OFA.UI then OFA.UI.Refresh() end
  if OFA.Window then OFA.Window.Refresh() end
  OFA.recomputes = (OFA.recomputes or 0) + 1
end

-- Light refresh (QUEST_LOG_UPDATE fires on every mob killed or item looted): only re-reads the log.
-- The route is recomputed only when the set of quests or their completion state changes.
function OFA.LightRefresh()
  if not (SousouPathDB and OFA.ctx) then return end
  local ctx = OFA.ctx
  local active, override, unknown = GetActive()
  local probe = { active = active, completed = ctx.completed, level = UnitLevel("player") or ctx.level }
  if logSignature(probe) ~= OFA.lastSig then
    OFA.RequestRecompute(0.5)
    return
  end
  ctx.active, ctx.xpOverride, ctx.unknown = active, override, unknown
  ctx.logUsed = U.count(active)
  ctx.xp, ctx.xpMax = UnitXP("player") or ctx.xp, UnitXPMax("player") or ctx.xpMax
  OFA.lightRefreshes = (OFA.lightRefreshes or 0) + 1
  if OFA.UI then OFA.UI.Refresh() end
end

-- real pace: XP earned this session
local lastXP, lastMax, lastLvl
function OFA.OnXP()
  local xp, mx, lvl = UnitXP("player") or 0, UnitXPMax("player") or 0, UnitLevel("player") or 1
  if lastXP then
    local gained = (lvl > lastLvl) and ((lastMax - lastXP) + xp) or (xp - lastXP)
    if gained > 0 then
      local now = GetTime and GetTime() or 0
      OFA.Guide.AddXP(now, gained)
      local rested = GetXPExhaustion and GetXPExhaustion()
      if OFA.Learn then OFA.Learn.OnXP(gained, now, type(rested) == "number" and rested > 0) end
    end
  end
  lastXP, lastMax, lastLvl = xp, mx, lvl
end

local pending = false
function OFA.RequestRecompute(delay)
  if pending then return end
  pending = true
  C_Timer.After(delay or 0.3, function()
    pending = false
    OFA.Recompute()
  end)
end

---------------------------------------------------------------- zones
local zoneLookup
local function buildZoneLookup()
  zoneLookup = {}
  for area, Z in pairs(OFA.Zones) do
    if not Z.hub then
      local full = Z.name:lower():gsub("[^%a]", "")
      zoneLookup[full] = area
      zoneLookup[(Z.name:lower():match("^(%a+)"))] = area
    end
  end
end

local zoneList = OFA.ZoneList

local function describeZones()
  local names = {}
  for _, z in ipairs(zoneList()) do
    if SousouPathDB.zones[z.area] then names[#names + 1] = z.name end
  end
  return #names > 0 and table.concat(names, ", ") or "none"
end

---------------------------------------------------------------- slash
local handlers = {}

handlers.lang = function(arg)
  arg = (arg or ""):lower()
  local map = { auto = "auto", en = "enUS", it = "itIT", de = "deDE", fr = "frFR", es = "esES" }
  local code = map[arg]
  if not code then
    say(Tr("usage: /sp lang auto|en|it|de|fr|es  - now: ") .. ((SousouPathDB.lang) or "auto"))
    return
  end
  SousouPathDB.lang = code
  OFA.ApplyLanguage()
  say(Tr("language of the texts changed: type /reload to apply it everywhere"))
end

handlers.marks = function(arg)
  arg = (arg or ""):lower()
  local on
  if arg == "on" then on = true elseif arg == "off" then on = false else on = SousouPathDB.marks == false end
  if OFA.Marks then OFA.Marks.Toggle(on) else SousouPathDB.marks = on end
  say(Tr("markers over the NPCs and mobs of the step: ") .. (on and Tr("on") or Tr("off")))
end

handlers.share = function(arg)
  arg = (arg or ""):lower()
  if arg == "on" or arg == "off" then SousouPathDB.share = (arg == "on") end
  if arg == "remind off" or arg == "remind on" then
    SousouPathDB.shareRemind = (arg == "remind on")
    say(Tr("share reminder: ") .. (SousouPathDB.shareRemind and Tr("on") or Tr("off")))
    return
  end
  if arg == "" and OFA.Share then OFA.Share.Show() end
  local nc, nr, na = 0, 0, 0
  if OFA.Sync then nc, nr, na = OFA.Sync.Status() end
  say(string.format(Tr("sharing with the other players: %s (%d contacts, %d reports, %d corrections in use)"),
    SousouPathDB.share ~= false and Tr("on") or Tr("off"), nc, nr, na))
end

handlers.dungeons = function(arg)
  arg = (arg or ""):lower()
  if arg == "on" then SousouPathDB.dungeons = true
  elseif arg == "off" then SousouPathDB.dungeons = false
  else SousouPathDB.dungeons = not (SousouPathDB.dungeons ~= false) end
  say(Tr("dungeon quests in the route: ") .. (SousouPathDB.dungeons ~= false and Tr("yes") or Tr("no")))
  OFA.Recompute()
end

handlers.zone = function(arg)
  if not zoneLookup then buildZoneLookup() end
  local cmd, rest = (arg or ""):match("^(%S*)%s*(.-)$")
  cmd = cmd:lower()
  local function resolve(word)
    word = (word or ""):lower():gsub("[^%a]", "")
    return zoneLookup[word]
  end
  if cmd == "add" or cmd == "remove" then
    local a = resolve(rest)
    if not a then say(Tr("unknown zone. Use /sp zones")); return end
    SousouPathDB.zones[a] = (cmd == "add") or nil
  elseif cmd == "" then
    say(Tr("usage: /sp zone <name...>  or  /sp zone add|remove <name>"))
    return
  else
    local set, any = {}, false
    for word in (cmd .. " " .. rest):gmatch("%S+") do
      local a = resolve(word)
      if a then set[a] = true; any = true end
    end
    if not any then say(Tr("no zone recognized. Use /sp zones")); return end
    SousouPathDB.zones = set
  end
  say(Tr("zones: ") .. describeZones())
  OFA.Recompute()
end

handlers.zones = function()
  local t = {}
  for _, z in ipairs(zoneList()) do
    t[#t + 1] = string.format("%s%s (%d-%d)", SousouPathDB.zones[z.area] and "[x] " or "[ ] ", z.name, z.min, z.max)
  end
  say(table.concat(t, " | "))
end

handlers.skip = function()
  local st = OFA.Guide.Shown()
  if not st then say(Tr("no stop to skip")); return end
  local n = 0
  for _, it in ipairs(st.items) do
    if not (OFA.ctx and OFA.Guide.ItemDone(it, OFA.ctx)) then
      if it.kind == "dungeon" then
        OFA.sessionSkip["d:" .. it.inst] = true
        SousouPathDB.ignoredDungeons[it.inst] = true
      elseif it.q then
        OFA.sessionSkip[it.q] = true
      end
      n = n + 1
    end
  end
  OFA.Guide.snap = nil
  say(string.format(Tr("stop skipped (%d steps) until /reload; /sp unskip to bring it back"), n))
  OFA.Recompute()
end

handlers.unskip = function()
  OFA.sessionSkip = {}
  SousouPathDB.ignored = {}
  SousouPathDB.ignoredDungeons = {}
  say(Tr("ignored quests and dungeons restored"))
  OFA.Recompute()
end

handlers.elite = function(arg)
  arg = (arg or ""):lower()
  if arg == "on" then SousouPathDB.allowElite = true
  elseif arg == "off" then SousouPathDB.allowElite = false
  else SousouPathDB.allowElite = not SousouPathDB.allowElite end
  say(Tr("elite quests: ") .. (SousouPathDB.allowElite and Tr("included") or Tr("excluded")))
  OFA.Recompute()
end

handlers.plan = function()
  if not OFA.plan then say(Tr("no plan")); return end
  local p = OFA.plan
  say(string.format(Tr("plan: %d steps, level %d->%d, ~%s"), #p.steps, p.startLevel, p.endLevel, U.fmtTime(p.seconds)))
  for i = 1, math.min(10, #p.steps) do
    local a, b = OFA.UI.StepText(p.steps[i])
    say(i .. ". " .. a .. (b and (" - " .. b) or ""))
  end
end

handlers.where = function()
  local pos, ui = GetPlayerPos()
  local build = select(4, GetBuildInfo())
  if pos then
    say(string.format(Tr("uiMapID %s, zone %s (%s), x=%.1f y=%.1f, build %s"), tostring(ui), tostring(pos.z), OFA.Zones[pos.z].name, pos.x, pos.y, tostring(build)))
  else
    say("uiMapID " .. tostring(ui) .. Tr(" (not a supported zone), build ") .. tostring(build))
  end
end

handlers.debug = function()
  local n = 0
  for _ in pairs(OFA.Data.quests) do n = n + 1 end
  say(string.format(Tr("quests in DB: %d | plan: %d steps in %.1f ms | log quests not in DB: %d"),
    n, OFA.plan and #OFA.plan.steps or 0, OFA.planMs or 0, OFA.ctx and OFA.ctx.unknown or 0))
  say(string.format(Tr("route recomputes: %d | light refreshes: %d"), OFA.recomputes or 0, OFA.lightRefreshes or 0))
  if OFA.lastError then say(Tr("last error: ") .. tostring(OFA.lastError)) end
  if OFA.Learn then
    local d = SousouPathCharDB and SousouPathCharDB.learn or {}
    say(string.format("learned: mob XP %.2f of quest XP (%d quest XP seen), pace on the route %s",
      OFA.Router.MOB_XP_FACTOR or 0, math.floor(d.q or 0), OFA.Learn.Pace() and string.format("%.2f", OFA.Learn.Pace()) or "-"))
  end
  if OFA.ctx then
    say(string.format(Tr("level %d, route: %s, zones: %s, completed: %d, in log: %d"),
      OFA.ctx.level, OFA.ctx.profile.name, describeZones(), U.count(OFA.ctx.completed), U.count(OFA.ctx.active)))
  end
end

handlers.dungeon = function(arg)
  local s = OFA.suggestion
  if (arg or ""):lower() == "ignore" and s then
    SousouPathDB.ignoredDungeons[s.dungeon.id] = true
    say(Tr("dungeon ignored: ") .. s.dungeon.name)
    OFA.Recompute()
  elseif s then
    say(string.format(Tr("%s: %d linked quests (%d in log). Entrance: zone %d (%.1f, %.1f)%s"),
      s.dungeon.name, s.n, #s.active, s.dungeon.entrance.z, s.dungeon.entrance.x, s.dungeon.entrance.y,
      s.dungeon.verify and Tr(" [to verify]") or ""))
  else
    say(Tr("no dungeon recommended right now"))
  end
end

handlers.style = function(arg)
  local k = (arg or ""):upper()
  if OFA.Skin.Set(k) then
    say(Tr("box style: ") .. k .. " " .. OFA.Skin.LIST[k].name)
  else
    say(Tr("usage: /sp style A|B|C  (A Grimoire, B Classic WoW, C Minimal glass) - now: ") .. OFA.Skin.Key())
  end
end

handlers.config = function() OFA.Window.Toggle("options") end
handlers.wizard = function() OFA.Wizard.Open() end
handlers.menu = function() OFA.BlizzOptions.Open() end

handlers.pins = function(arg)
  arg = (arg or ""):lower()
  local P = SousouPathDB.pins
  if arg == "map" then P.map = not P.map
  elseif arg == "minimap" then P.minimap = not P.minimap
  elseif arg == "on" then P.map, P.minimap = true, true
  elseif arg == "off" then P.map, P.minimap = false, false
  elseif arg == "debug" then
    local st = OFA.MapPins.Stats()
    say(string.format(Tr("pins: %d computed, %d on map, %d on minimap, map hooked: %s%s"), st.pins, st.world, st.mini, tostring(st.hooked), st.err and (" (error: " .. st.err .. ")") or ""))
    return
  else
    say(Tr("usage: /sp pins on|off|map|minimap|debug  (map: ") .. tostring(P.map) .. ", minimap: " .. tostring(P.minimap) .. ")")
    return
  end
  OFA.MapPins.Refresh()
  say(string.format(Tr("quest pins - map: %s, minimap: %s"), P.map and Tr("yes") or Tr("no"), P.minimap and Tr("yes") or Tr("no")))
end

handlers.minimap = function(arg)
  arg = (arg or ""):lower()
  local show
  if arg == "on" then show = true elseif arg == "off" then show = false else show = SousouPathDB.minimap.hide end
  OFA.Minimap.SetShown(show)
  say(Tr("minimap button: ") .. (show and Tr("shown") or Tr("hidden")))
end

handlers.lock = function(arg)
  arg = (arg or ""):lower()
  if arg == "on" then SousouPathDB.locked = true
  elseif arg == "off" then SousouPathDB.locked = false
  else SousouPathDB.locked = not SousouPathDB.locked end
  say(Tr("positions ") .. (SousouPathDB.locked and Tr("locked") or Tr("unlocked (drag the box and the arrow)")))
end

handlers.arrow = function(arg)
  arg = (arg or ""):lower()
  if arg == "reset" then
    SousouPathDB.arrowPos = nil
    OFA.Arrow.Reanchor()
    say(Tr("arrow re-attached to the box"))
  elseif arg == "off" or arg == "on" then
    SousouPathDB.arrow = (arg == "on")
    OFA.Recompute()
  else
    say(Tr("usage: /sp arrow reset | on | off  (drag the arrow to move it)"))
  end
end
handlers.show = function() OFA.UI.Show() end
handlers.hide = function() OFA.UI.Hide() end
handlers.replan = function()
  OFA.Route.Rebuild(Tr("asked by you"))
  say(Tr("recalculating your route..."))
end

handlers.reset = function()
  SousouPathDB = nil
  say(Tr("settings reset: type /reload"))
end

local function help()
  say(Tr("commands: /sp (window) [show|hide (box)|config|plan|skip|unskip|replan|where|debug|lock|wizard|menu|minimap|pins|marks|lang]"))
  say(Tr("  /sp share (share data)   /sp share on|off   /sp share remind on|off"))
  say(Tr("  /sp dungeons [on|off]   /sp zone <names>   /sp zones"))
  say(Tr("  /sp elite [on|off]   /sp dungeon [ignore]   /sp arrow reset   /sp style A|B|C   /sp reset"))
end

SLASH_SOUSOUPATH1 = "/sp"
SLASH_SOUSOUPATH2 = "/sousou"
SlashCmdList["SOUSOUPATH"] = function(msg)
  local cmd, rest = (msg or ""):match("^(%S*)%s*(.-)$")
  cmd = cmd:lower()
  if cmd == "" then
    if OFA.Window then OFA.Window.Toggle("route") end
  elseif handlers[cmd] then
    local ok, err = pcall(handlers[cmd], rest)
    if not ok then say(Tr("error: ") .. tostring(err)) end
  else
    help()
  end
end

---------------------------------------------------------------- events
-- Saved per CHARACTER (SousouPathCharDB): the zones, the wizard, ignored quests and the route choices.
-- Shared by the account (SousouPathDB): box style, pins, positions, minimap button.
-- The code keeps using SousouPathDB.<key>: these keys are redirected to the character table.
local CHAR_KEYS = { zones = true, wizardDone = true, ignored = true, ignoredDungeons = true,
  dungeons = true, autoZones = true, allowElite = true }
OFA.CHAR_KEYS = CHAR_KEYS

function OFA.ApplyDefaults()
  local DB = SousouPathDB
  SousouPathCharDB = SousouPathCharDB or {}
  for k, v in pairs(DEFAULTS) do
    if DB[k] == nil then
      if type(v) == "table" then DB[k] = U.copy(v) else DB[k] = v end
    end
  end
  -- 1.0.4: the automatic Blizzard map pin is off by default (the arrow guides you); turn it off once for everyone
  if not DB.wpOff104 then
    DB.wpOff104 = true
    if DB.waypoint then
      DB.waypoint = false
      if C_Map and C_Map.ClearUserWaypoint then pcall(C_Map.ClearUserWaypoint) end
    end
  end
  -- 1.0.7: the recommended paths are computed by the route builder (the old ones were written by hand). Once per
  -- character that already had zones: zones reset to the new path, route rebuilt, wizard shown again to see it.
  -- Box style, positions and the other options stay as they are.
  local CDB = SousouPathCharDB
  if not CDB.paths107 then
    CDB.paths107 = true
    if CDB.zones and (UnitLevel("player") or 1) < (OFA.MAX_LEVEL or 60) then
      DB.zones = OFA.ZonePicker.Path(OFA.RaceID(), OFA.PlayerFaction, UnitLevel("player"))
      CDB.route = nil
      DB.wizardDone = nil
      say(Tr("1.0.7: new recommended path (computed by the route builder): your zones were reset to it and the route is ")
        .. Tr("rebuilt. The setup wizard opens so you can check it or change it."))
    end
  end
  if not DB.zones then
    local raceID = OFA.RaceID()
    DB.zones = OFA.ZonePicker.Path(raceID, OFA.PlayerFaction, UnitLevel("player"))
  end
end

local function init()
  SousouPathDB = SousouPathDB or {}
  OFA.ApplyLanguage()                       -- the saved language of the texts (or the client's)
  SousouPathCharDB = SousouPathCharDB or {}
  local DB = SousouPathDB
  -- older versions kept these per account: drop them (each character gets its own wizard and zones)
  for k in pairs(CHAR_KEYS) do rawset(DB, k, nil) end
  setmetatable(DB, {
    __index = function(_, k) if CHAR_KEYS[k] then return SousouPathCharDB[k] end end,
    __newindex = function(t, k, v) if CHAR_KEYS[k] then SousouPathCharDB[k] = v else rawset(t, k, v) end end,
  })
  OFA.ApplyDefaults()
  OFA.Router.Prepare()
  -- character faction
  do
    local raceID = OFA.RaceID()
    local grp = UnitFactionGroup and select(1, UnitFactionGroup("player"))
    OFA.PlayerFaction = (grp == "Horde" and "H") or (grp == "Alliance" and "A") or OFA.RaceFaction[raceID or 0] or "A"
  end
  -- real map sizes (yards) to estimate travel times better
  if C_Map and C_Map.GetMapWorldSize then
    for _, Z in pairs(OFA.Zones) do
      if Z.ui then
        local ok, w = pcall(C_Map.GetMapWorldSize, Z.ui)
        if ok and type(w) == "number" and w > 100 then Z.yd = w end
      end
    end
  end
  if not DB.zones then
    local raceID = OFA.RaceID()
    DB.zones = OFA.ZonePicker.Path(raceID, OFA.PlayerFaction, UnitLevel("player"))
  end
  buildZoneLookup()
end

-- the wizard of a character not set up yet: a little after login, and after the intro movie of a new character
-- (the Escape that skips the movie would close it)
local function inMovie()
  return (InCinematic and InCinematic()) or (IsInCinematicScene and IsInCinematicScene()) or false
end
local movieWait
function OFA.OpenWizardSoon()
  local function open()
    if not (OFA.Wizard and SousouPathDB and not SousouPathDB.wizardDone) then return end
    if inMovie() then
      if not movieWait then
        movieWait = CreateFrame("Frame")
        for _, e in ipairs({ "CINEMATIC_STOP", "STOP_MOVIE" }) do pcall(movieWait.RegisterEvent, movieWait, e) end
        movieWait:SetScript("OnEvent", function(self)
          self:UnregisterAllEvents()
          movieWait = nil
          C_Timer.After(2.0, OFA.OpenWizardSoon)
        end)
      end
      return
    end
    OFA.Wizard.Open()
  end
  C_Timer.After(2.0, open)
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:SetScript("OnEvent", function(self, event, arg1, ...)
  if event == "ADDON_LOADED" then
    if arg1 ~= ADDON then return end
    init()
    self:UnregisterEvent("ADDON_LOADED")
    self:RegisterEvent("PLAYER_LOGIN")
  elseif event == "PLAYER_LOGIN" then
    OFA.ApplyDefaults()                    -- the character table is ready now (and complete for a new character)
    -- names of the game in the client's language (non-English clients: read from the game, a few at a time)
    if OFA.Names then
      local ok, err = pcall(OFA.Names.Start)
      if not ok then say(Tr("error: ") .. tostring(err)) end
    end
    if OFA.UI then
      local ok, err = pcall(OFA.UI.Create)
      if not ok then say(Tr("UI error: ") .. tostring(err)) end
    end
    if OFA.Minimap then
      local ok, err = pcall(OFA.Minimap.Create)
      if not ok then say(Tr("minimap button error: ") .. tostring(err)) end
    end
    if OFA.BlizzOptions then
      local ok, err = pcall(OFA.BlizzOptions.Register)
      if not ok then say(Tr("options panel error: ") .. tostring(err)) end
    end
    for _, e in ipairs({ "QUEST_ACCEPTED", "QUEST_TURNED_IN", "QUEST_REMOVED", "QUEST_LOG_UPDATE",
      "PLAYER_LEVEL_UP", "ZONE_CHANGED_NEW_AREA", "PLAYER_ENTERING_WORLD", "PLAYER_XP_UPDATE",
      "UPDATE_FACTION", "BAG_UPDATE_DELAYED", "CHAT_MSG_SYSTEM", "TAXIMAP_OPENED", "TRAINER_SHOW", "MERCHANT_SHOW" }) do
      self:RegisterEvent(e)
    end
    -- your own spells only (the Hearthstone): not every cast of every unit around you
    if self.RegisterUnitEvent then self:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
    else self:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED") end
    OFA.bindLoc = GetBindLocation and safe(GetBindLocation) or nil
    OFA.OnXP()
    OFA.RequestRecompute(1.0)
    if not SousouPathDB.wizardDone then OFA.OpenWizardSoon() end
  elseif event == "QUEST_LOG_UPDATE" then
    OFA.LightRefresh()
  elseif event == "PLAYER_XP_UPDATE" then
    OFA.OnXP()
  elseif event == "BAG_UPDATE_DELAYED" then
    -- recompute only if the materials some quests need changed (bags change all the time)
    local sig = matSignature(OFA.ReadMaterials())
    if sig ~= OFA.matSig then OFA.matSig = sig; OFA.RequestRecompute(1.0) end
  elseif event == "TAXIMAP_OPENED" then
    OFA.ReadFlights()               -- saved for the next route build (the route you follow does not change by itself)
    if OFA.Wizard and OFA.Wizard.OnFlights then OFA.Wizard.OnFlights() end
    if OFA.UI then OFA.UI.Refresh() end
  elseif event == "TRAINER_SHOW" then
    -- your class trainer (not a profession one): spells learned up to this level
    local trade = IsTradeskillTrainer and safe(IsTradeskillTrainer)
    if trade then return end
    local lvl = UnitLevel("player")
    if type(lvl) == "number" and not (issecretvalue and issecretvalue(lvl)) then SousouPathCharDB.trainedAt = lvl end
    if OFA.ctx then
      OFA.ctx.trainedAt = SousouPathCharDB.trainedAt
      if OFA.Route.MarkTravel("train", OFA.ctx) then OFA.RequestRecompute(0.5) end
    end
  elseif event == "MERCHANT_SHOW" then
    if OFA.ctx and OFA.Route.MarkTravel("vendor", OFA.ctx) then OFA.RequestRecompute(0.5) end
  elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
    local unit, spellID = arg1, select(2, ...)
    if issecretvalue and (issecretvalue(unit) or issecretvalue(spellID)) then return end   -- hidden by the game
    if unit ~= "player" or spellID ~= 8690 then return end           -- 8690: Hearthstone
    if OFA.ctx and OFA.Route.MarkTravel("hearth", OFA.ctx) then OFA.RequestRecompute(0.5) end
    -- learn the real cooldown of the stone on this server
    C_Timer.After(1.0, function()
      local start, dur = safe(GetItemCooldown, 6948)
      if type(dur) == "number" and dur > 60 then SousouPathDB.hearthCD = math.floor(dur + 0.5) end
    end)
  elseif event == "CHAT_MSG_SYSTEM" then
    -- "<place> is now your home.": the bind point changed
    local loc = GetBindLocation and safe(GetBindLocation) or nil
    if loc and loc ~= OFA.bindLoc then
      OFA.bindLoc = loc
      if OFA.ctx and OFA.Route.MarkTravel("bind", OFA.ctx) then OFA.RequestRecompute(0.5) end
    end
  elseif event == "UPDATE_FACTION" then
    local rep = OFA.ReadReputation()
    local t = {}
    for f, v in pairs(rep) do t[#t + 1] = f .. ":" .. math.floor((v or 0) / 250) end
    table.sort(t)
    local sig = table.concat(t, ",")
    if sig ~= OFA.repSig then OFA.repSig = sig; OFA.RequestRecompute(2.0) end
  else
    OFA.RequestRecompute(0.5)
  end
end)
