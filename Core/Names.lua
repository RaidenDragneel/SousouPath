local ADDON, OFA = ...
-- Names of the game (quests, NPCs, items, zones) in the language of the game client, so that the box shows what you
-- see in the game. The quest database is in English: on a non-English client each name is read from the game
-- itself (quest titles, item names, creature names through a tooltip, zone names from the map) and written over
-- the English one in the data (the English one is kept in nameEN / nEN). The game does not know every name at once:
-- they are read a few at a time, the missing ones are asked to the server, and what was found is saved per client
-- language (SousouPathDB.l10n), so the next sessions start with all of them. English client: nothing to do.
local N = {}
OFA.Names = N

local active, cache = false, nil
local npcRefs, npcIdRefs, itemRefs, questQ = {}, {}, {}, {}
local queue, qi = {}, 1               -- what is still to read: { kind, key }
local dirty, frame = false, nil
local SLICE = 40                      -- names read per tick (4 ticks a second)

local function secret(v) return issecretvalue and issecretvalue(v) end
local function good(s) return type(s) == "string" and not secret(s) and s ~= "" and not s:find("^%?") end

local function questTitle(id)
  if not C_QuestLog then return nil end
  local t
  if C_QuestLog.GetTitleForQuestID then t = C_QuestLog.GetTitleForQuestID(id)
  elseif C_QuestLog.GetQuestInfo then t = C_QuestLog.GetQuestInfo(id) end
  if good(t) then return t end
  if C_QuestLog.RequestLoadQuestByID then pcall(C_QuestLog.RequestLoadQuestByID, id) end
  return nil
end

local scanTip
local function npcName(id)
  local link = "unit:Creature-0-0-0-0-" .. id .. "-0000000000"
  if C_TooltipInfo and C_TooltipInfo.GetHyperlink then
    local ok, d = pcall(C_TooltipInfo.GetHyperlink, link)
    local l = ok and d and d.lines and d.lines[1]
    local t = l and l.leftText
    return good(t) and t or nil
  end
  if not CreateFrame then return nil end
  if not scanTip then
    scanTip = CreateFrame("GameTooltip", "SousouPathScanTip", UIParent, "GameTooltipTemplate")
  end
  scanTip:SetOwner(UIParent, "ANCHOR_NONE")
  pcall(scanTip.SetHyperlink, scanTip, link)
  local fs = _G["SousouPathScanTipTextLeft1"]
  local t = fs and fs:GetText()
  scanTip:Hide()
  return good(t) and t or nil
end

local function itemName(id)
  local t
  if C_Item and C_Item.GetItemNameByID then t = C_Item.GetItemNameByID(id)
  elseif GetItemInfo then t = GetItemInfo(id) end
  if good(t) then return t end
  if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
  return nil
end

-- write a name found over the English one, everywhere it is used
local function setQuest(id, name)
  local q = questQ[id]
  if q and q.name ~= name then q.nameEN = q.nameEN or q.name; q.name = name; dirty = true end
end
local function setNpc(en, id, name)
  for _, ref in ipairs(npcRefs[en] or {}) do
    local t, k = ref[1], ref[2]
    if t[k] ~= name then t[k .. "EN"] = t[k .. "EN"] or t[k]; t[k] = name; dirty = true end
  end
  for _, o in ipairs(npcIdRefs[id] or {}) do
    if o.name ~= name then o.nameEN = o.nameEN or o.name; o.name = name; dirty = true end
  end
end
local function setItem(id, name)
  for _, ref in ipairs(itemRefs[id] or {}) do
    local t, k = ref[1], ref[2]
    if t[k] ~= name then t[k .. "EN"] = t[k .. "EN"] or t[k]; t[k] = name; dirty = true end
  end
end

local function add(list, key, v) local t = list[key]; if not t then t = {}; list[key] = t end; t[#t + 1] = v end

-- the English name of an NPC (as stored in a saved route) in the client's language
function N.Npc(en)
  if not (active and en) then return en end
  local id = OFA.NpcIds and OFA.NpcIds[en]
  return (id and cache.n[id]) or en
end

-- a spell name (class teleports) in the client's language
function N.Spell(id, en)
  if not active then return en end
  local t
  if C_Spell and C_Spell.GetSpellName then t = C_Spell.GetSpellName(id)
  elseif GetSpellInfo then t = GetSpellInfo(id) end
  return good(t) and t or en
end

local function step()
  local done = 0
  while done < SLICE and qi <= #queue do
    local job = queue[qi]
    qi = qi + 1
    local kind, key = job[1], job[2]
    if kind == "q" and not cache.q[key] then
      local t = questTitle(key)
      if t then cache.q[key] = t; setQuest(key, t) end
      done = done + 1
    elseif kind == "n" then
      local id = OFA.NpcIds[key]
      if id and not cache.n[id] then
        local t = npcName(id)
        if t then cache.n[id] = t; setNpc(key, id, t) end
        done = done + 1
      end
    elseif kind == "nid" and not cache.n[key] then
      local t = npcName(key)
      if t then cache.n[key] = t; setNpc("", key, t) end
      done = done + 1
    elseif kind == "i" and not cache.i[key] then
      local t = itemName(key)
      if t then cache.i[key] = t; setItem(key, t) end
      done = done + 1
    end
  end
  if qi > #queue then
    -- one more pass later for what the server had not sent yet (asked meanwhile), then stop
    if not N.retried then
      N.retried = true
      local again = {}
      for _, job in ipairs(queue) do
        local k, key = job[1], job[2]
        local have = (k == "q" and cache.q[key]) or (k == "i" and cache.i[key]) or (k == "nid" and cache.n[key])
          or (k == "n" and cache.n[OFA.NpcIds[key] or 0])
        if not have then again[#again + 1] = job end
      end
      queue, qi = again, 1
      N.wait = 30                   -- seconds before the second pass
    else
      queue, qi = {}, 1
    end
  end
  if dirty then
    dirty = false
    if OFA.UI and OFA.UI.Refresh then OFA.UI.Refresh() end
    if OFA.Window and OFA.Window.Refresh and SousouPathWindow and SousouPathWindow:IsShown() then OFA.Window.Refresh() end
  end
end

function N.Start()
  local loc = GetLocale and GetLocale() or "enUS"
  if loc == "enUS" or loc == "enGB" or active then return end
  active = true
  local DB = SousouPathDB
  if not (DB.l10n and DB.l10n.loc == loc) then DB.l10n = { loc = loc, q = {}, n = {}, i = {} } end
  cache = DB.l10n
  -- zones: the map knows them at once
  if C_Map and C_Map.GetMapInfo then
    for _, Z in pairs(OFA.Zones) do
      local info = Z.ui and C_Map.GetMapInfo(Z.ui)
      if info and good(info.name) then Z.nameEN = Z.nameEN or Z.name; Z.name = info.name end
    end
  end
  -- where each name is used
  OFA.Router.Prepare()
  local npcSeen, itemSeen = {}, {}
  local route = OFA.Route and OFA.Route.Get()
  local first = {}
  for _, r in ipairs((route and route.steps) or {}) do if r[2] then first[r[2]] = true end end
  local later = {}
  for id, q in pairs(OFA.Data.quests) do
    questQ[id] = q
    for _, k in ipairs({ "s", "f" }) do
      local e = q[k]
      if e and e.n then add(npcRefs, e.n, { e, "n" }); npcSeen[e.n] = true end
    end
    for _, o in ipairs(q.o or {}) do
      if o.id and o.t == "kill" then add(npcIdRefs, o.id, o)
      elseif o.id and o.t == "item" then add(itemRefs, o.id, { o, "name" }); itemSeen[o.id] = true end
    end
    if q.s and q.s.drop and q.s.item then add(itemRefs, q.s.item, { q.s, "drop" }); itemSeen[q.s.item] = true end
    -- the quests of your route first
    if first[id] then queue[#queue + 1] = { "q", id } else later[#later + 1] = { "q", id } end
  end
  for _, list in pairs(OFA.Services or {}) do
    if type(list) == "table" then
      for _, e in ipairs(list) do
        if type(e) == "table" and type(e[4]) == "string" then add(npcRefs, e[4], { e, 4 }); npcSeen[e[4]] = true end
      end
    end
  end
  -- what is already known from earlier sessions
  for id, t in pairs(cache.q) do setQuest(id, t) end
  for en in pairs(npcSeen) do
    local id = OFA.NpcIds and OFA.NpcIds[en]
    if id and cache.n[id] then setNpc(en, id, cache.n[id]) end
  end
  for id in pairs(itemSeen) do if cache.i[id] then setItem(id, cache.i[id]) end end
  for en in pairs(npcSeen) do queue[#queue + 1] = { "n", en } end
  for id in pairs(itemSeen) do queue[#queue + 1] = { "i", id } end
  for id in pairs(npcIdRefs) do queue[#queue + 1] = { "nid", id } end
  for _, j in ipairs(later) do queue[#queue + 1] = j end
  -- the kill objectives keep their own creature id: their names too
  for id in pairs(npcIdRefs) do
    if cache.n[id] then setNpc("", id, cache.n[id]) end
  end
  if CreateFrame then
    frame = CreateFrame("Frame")
    frame.acc = 0
    frame:SetScript("OnUpdate", function(self, el)
      self.acc = self.acc + (el or 0)
      if N.wait then N.wait = N.wait - (el or 0); if N.wait > 0 then return end; N.wait = nil end
      if self.acc < 0.25 then return end
      self.acc = 0
      if #queue == 0 then self:SetScript("OnUpdate", nil); return end
      step()
    end)
  end
  dirty = true
  step()
end

-- tests: read everything at once
function N.RunAll() while #queue > 0 do step(); N.wait = nil end end
