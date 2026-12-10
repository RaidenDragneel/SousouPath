local ADDON, OFA = ...
local Tr = OFA.T
local L, U = OFA.L, OFA.Util
local P = OFA.Pins
local UI = {}
OFA.UI = UI

local f

local CYAN, GOLD, DIM, WHITE, OFF = "|cff66ccff", "|cffffd100", "|cff9d9d9d", "|cffffffff", "|r"
local W = 300

local function zoneName(z)
  local Z = OFA.Zones[z]
  return Z and Z.name or "?"
end

-- parts of a step: action, quest, level, npc, extra (also used by the tooltip and /sp plan)
function UI.StepParts(s)
  local p = { kind = s.kind, zone = zoneName(s.z) }
  if s.kind == "pickup" then
    p.action, p.quest, p.lvl, p.npc = L.take, s.name, s.qlvl, s.who
    p.extra = s.turn and L.deliver_to:format(s.turn) or nil
    local q = OFA.Data.quests[s.q or 0]
    if q and q.s and q.s.drop then p.extra = Tr("starts with \"") .. q.s.drop .. "\" (" .. (q.s.n or "?") .. ")" end
  elseif s.kind == "objective" then
    p.action, p.quest, p.lvl = OFA.QuestList.ObjectiveVerb(OFA.Data.quests[s.q or 0]), s.name, s.qlvl
    p.extra = (s.what and s.what ~= "") and s.what or nil
    if s.turn then
      local d = L.deliver_to:format(s.turn)
      p.extra = p.extra and (p.extra .. "  -  " .. d) or d
    end
  elseif s.kind == "turnin" then
    p.action, p.quest, p.lvl, p.npc = L.hand, s.name, s.qlvl, s.who
  elseif s.kind == "dungeon" then
    p.action, p.quest = L.dungeon_word, s.name
    p.extra = L.group_needed:format(#(s.quests or {}))
  elseif s.kind == "bind" then
    p.action, p.quest, p.npc = Tr("Set your Hearthstone"), Tr("at the inn"), s.inn
  elseif s.kind == "hearth" then
    p.action, p.quest = Tr("Use your Hearthstone"), s.inn and (Tr("back to ") .. s.inn) or ""
  elseif s.kind == "flight" then
    p.action, p.quest, p.npc = Tr("Unlock the flight point"), "", s.who
  elseif s.kind == "grind" then
    p.action, p.quest, p.npc = s.name, "", s.who
  elseif s.kind == "train" then
    p.action, p.quest, p.npc = Tr("Train your new spells"), "", s.who
  elseif s.kind == "vendor" then
    p.action, p.quest, p.npc = Tr("Sell, repair and restock"), "", s.who
  elseif s.kind == "abandon" then
    p.action, p.quest, p.lvl = Tr("Abandon"), s.name, s.qlvl
    p.extra = Tr("quest log full: it is no longer worth it")
  else
    p.action, p.quest = "?", "?"
  end
  return p
end

function UI.StepText(s)
  local p = UI.StepParts(s)
  local main = CYAN .. p.action .. OFF .. " " .. WHITE .. tostring(p.quest) .. OFF
  if p.lvl and p.lvl > 0 then main = main .. DIM .. Tr(" (lvl ") .. p.lvl .. ")" .. OFF end
  local sub = p.npc and (GOLD .. p.npc .. OFF) or nil
  if p.extra then sub = sub and (sub .. " - " .. p.extra) or p.extra end
  return main, sub
end

---------------------------------------------------------------- objectives with counters (Questie style)
-- Returns: text, counter ("3/10" or ""), state (0 = not started, 1 = partial, 2 = complete)
function UI.ObjectiveLine(o)
  local text = o.text or o.name or ""
  local have, need = o.have, o.need
  local name, a, b = text:match("^(.-):%s*(%d+)/(%d+)%s*$")
  if not name then
    a, b, name = text:match("^(%d+)/(%d+)%s+(.+)$")
  end
  if name then
    have, need = tonumber(a), tonumber(b)
    text = name
  end
  local counter = ""
  if have and need and need > 0 then counter = have .. "/" .. need end
  local state = 0
  if o.done or (have and need and need > 0 and have >= need) then state = 2
  elseif have and have > 0 then state = 1 end
  return text, counter, state
end

---------------------------------------------------------------- frame and rows
local Th = OFA.Theme
local G = OFA.Guide
local Sk = OFA.Skin
local Q, OFFC = "\226\128\156", "\226\128\157"          -- typographic quotes “ ”

local function fs(parent, size, flags, template)
  local t = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlightSmall")
  Sk.Font(t, size, flags)
  t:SetJustifyH("LEFT")
  t:SetWordWrap(false)
  return t
end

local function solid(parent, layer, c)
  local t = parent:CreateTexture(nil, layer or "BACKGROUND")
  t:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
  return t
end

local function iconButton(parent, w, onClick, text)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(w, 18)
  if text then
    b.label = fs(b, 11)
    b.label:SetPoint("CENTER")
    b.label:SetJustifyH("CENTER")
    b.label:SetText(text)
    b.label:SetTextColor(Th.dim[1], Th.dim[2], Th.dim[3])
  else
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(13, 13)
    b.icon:SetPoint("CENTER")
  end
  b:SetScript("OnEnter", function(self)
    if self.label then self.label:SetTextColor(1, 1, 1) end
    if self.icon then self.icon:SetVertexColor(1, 1, 1, 1) end
    if self.tip then
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:AddLine(self.tip, 1, 1, 1)
      GameTooltip:Show()
    end
  end)
  b:SetScript("OnLeave", function(self)
    if self.label then self.label:SetTextColor(Th.dim[1], Th.dim[2], Th.dim[3]) end
    if self.icon then self.icon:SetVertexColor(Th.dim[1], Th.dim[2], Th.dim[3], 1) end
    GameTooltip:Hide()
  end)
  b:SetScript("OnClick", onClick)
  return b
end

-- generic row (created only when needed: no fixed limit)
local function newRow()
  local r = CreateFrame("Button", nil, f.body)
  r:SetWidth(W - 2)
  r.bg = solid(r, "BACKGROUND", { 0, 0, 0, 0 })
  r.bg:SetPoint("TOPLEFT", 6, 0)
  r.bg:SetPoint("BOTTOMRIGHT", -6, 0)
  r.accent = solid(r, "ARTWORK", Th.gold)
  r.accent:SetPoint("TOPLEFT", 6, 0)
  r.accent:SetPoint("BOTTOMLEFT", 6, 0)
  r.accent:SetWidth(3)
  r.iconBg = r:CreateTexture(nil, "BORDER")
  r.iconBg:SetTexture(Sk.M("disc"))
  r.iconBg:SetSize(20, 20)
  r.icon = r:CreateTexture(nil, "ARTWORK")
  r.icon:SetSize(13, 13)
  r.left = fs(r, 12, "", "GameFontHighlight")
  if r.left.SetWordWrap then r.left:SetWordWrap(false) end      -- one line: a long name is cut with "...", it never spills over the distance
  r.sub = fs(r, 10)
  r.right = fs(r, 11)
  r.right:SetJustifyH("RIGHT")
  r.count = fs(r, 11)
  r.count:SetJustifyH("RIGHT")
  r.pill = Sk.Pill(r, "BORDER")
  r.pbg = solid(r, "ARTWORK", { 1, 1, 1, 0.12 })
  r.pfg = solid(r, "OVERLAY", Th.gold)
  r.boxO = solid(r, "ARTWORK", Th.dim2)
  r.boxO:SetSize(12, 12)
  r.boxI = solid(r, "OVERLAY", Th.bg)
  r.boxI:SetSize(10, 10)
  r.boxI:SetPoint("CENTER", r.boxO, "CENTER")
  r.check = r:CreateTexture(nil, "OVERLAY")
  r.check:SetSize(13, 13)
  r.close = iconButton(r, 14, function(self)
    if self.qid then G.dismissed[self.qid] = true end
    if self.detour then OFA.Arrow.Detour(nil) end
    if self.flights then OFA.flightsNew = nil end
    UI.Refresh()
  end, "x")
  r:SetScript("OnEnter", function(self)
    if self.hl then self.bg:SetColorTexture(1, 1, 1, 0.05) end
    if self.q and OFA.HintTip then OFA.HintTip.Show(self, self.q, self.state, "ANCHOR_LEFT") end
  end)
  r:SetScript("OnLeave", function(self)
    self.bg:SetColorTexture(self.bgc[1], self.bgc[2], self.bgc[3], self.bgc[4])
    if OFA.HintTip then OFA.HintTip.Hide() end
  end)
  r:SetScript("OnClick", function(self)
    if self.click then self.click(); return end
    if type(self.target) == "table" then OFA.Arrow.PointTo(self.target) end
  end)
  return r
end

local rows, used = {}, 0
local function row()
  used = used + 1
  local r = rows[used]
  if not r then r = newRow(); rows[used] = r end
  return r
end

local function hexc(c) return string.format("|cff%02x%02x%02x", c[1] * 255, c[2] * 255, c[3] * 255) end

-- draws a row: o = { icon, iconColor, text, color, size, sub, right, rightColor, box = nil|false|true,
--                    count = "4/10", frac = 0.4, accent, bg, indent, q, state, target, close = qid|"detour", hl, h }
-- The style (Skin) decides icon circle, checkbox side, counter pill / inline / right, current-row look, progress bar.
local IN_PROGRESS_LINES = 4    -- "Your quests" lines in the box (the rest: "+N more")

local function put(y, o)
  local r = row()
  local S = Sk.Get()
  local x = 12 + (o.indent or 0)
  local size = o.size or 12
  if S.bigCurrent and o.count and o.accent and not o.box then size = size + 2 end
  r.bgc = o.bg or ((o.accent and S.current) or { 0, 0, 0, 0 })
  r.bg:SetColorTexture(r.bgc[1], r.bgc[2], r.bgc[3], r.bgc[4] or 1)
  if o.accent and S.accent then r.accent:Show() else r.accent:Hide() end
  r.iconBg:Hide(); r.icon:Hide(); r.check:Hide()
  r.boxO:Hide(); r.boxI:Hide(); r.close:Hide(); r.count:SetText(""); r.pill:Hide(); r.pbg:Hide(); r.pfg:Hide()
  local done = o.box == true

  -- left side: checkbox (Classic) or icon (Night: inside a circle)
  if S.checkLeft and o.box ~= nil then
    if done then
      Th.SetIcon(r.check, "check", Th.green)
      r.check:ClearAllPoints(); r.check:SetPoint("TOPLEFT", x, -4); r.check:Show()
    else
      r.boxO:SetColorTexture(0.66, 0.54, 0.30, 1)
      r.boxI:SetColorTexture(0.09, 0.06, 0.04, 1)
      r.boxO:ClearAllPoints(); r.boxO:SetPoint("TOPLEFT", x, -4); r.boxO:Show(); r.boxI:Show()
    end
    x = x + 19
  elseif o.icon and not (S.noIcons and o.box ~= nil) then
    Th.SetIcon(r.icon, o.icon, o.iconColor)
    r.icon:ClearAllPoints()
    if S.iconCircle then
      r.iconBg:SetVertexColor(S.iconCircle[1], S.iconCircle[2], S.iconCircle[3], S.iconCircle[4] or 1)
      r.iconBg:ClearAllPoints(); r.iconBg:SetPoint("TOPLEFT", x - 1, -1); r.iconBg:Show()
      r.icon:SetPoint("CENTER", r.iconBg, "CENTER")
      x = x + 25
    else
      r.icon:SetPoint("TOPLEFT", x, -4)
      x = x + 19
    end
    r.icon:Show()
  end

  -- right side: tick when done, else counter (pill / big / inline) or checkbox
  local rightW = 0
  local text = o.text or ""
  if done and not S.checkLeft then
    Th.SetIcon(r.check, "check", Th.green)
    r.check:ClearAllPoints(); r.check:SetPoint("TOPRIGHT", -12, -4); r.check:Show()
    rightW = 20
  elseif o.count and not done then
    if S.countInline then
      text = text .. "   " .. hexc(S.countInline) .. o.count .. "|r"
    else
      Sk.Font(r.count, S.countRight and size or 10, "")
      r.count:SetText(o.count)
      local cc = S.countRight or S.countColor or Th.gold
      r.count:SetTextColor(cc[1], cc[2], cc[3], cc[4] or 1)
      r.count:ClearAllPoints()
      local cw = (r.count.GetStringWidth and r.count:GetStringWidth()) or 24
      if type(cw) ~= "number" or cw <= 0 then cw = 24 end
      if S.countPill then
        local pw = cw + 14
        r.pill:Color(S.countPill); r.pill:Place(r, "TOPRIGHT", -12 - pw, -2, pw, 16)
        r.count:SetPoint("TOPRIGHT", -19, -4)
        rightW = pw + 4
      else
        r.count:SetPoint("TOPRIGHT", -12, -3)
        rightW = cw + 6
      end
    end
  elseif o.box ~= nil and not S.checkLeft then
    r.boxO:SetColorTexture(Th.dim2[1], Th.dim2[2], Th.dim2[3], 1)
    local ib = (S.bg or Th.bg)
    r.boxI:SetColorTexture(ib[1], ib[2], ib[3], 1)
    r.boxO:ClearAllPoints(); r.boxO:SetPoint("TOPRIGHT", -12, -4); r.boxO:Show(); r.boxI:Show()
    rightW = 18
  end
  if o.close then
    r.close:ClearAllPoints()
    r.close:SetPoint("TOPRIGHT", -8 - rightW, -2)
    r.close.qid = type(o.close) == "number" and o.close or nil
    r.close.detour = o.close == "detour"
    r.close.flights = o.close == "flights"
    r.close:Show()
    rightW = rightW + 16
  end
  r.right:SetText(o.right or "")
  if o.right then
    r.right:ClearAllPoints()
    r.right:SetPoint("TOPRIGHT", -(12 + rightW), -4)
    local rc = o.rightColor or Th.dim
    r.right:SetTextColor(rc[1], rc[2], rc[3])
    -- room for what is really written ("553 yd NW" is wider than "12 yd"): the left text never runs into it
    local rw = r.right.GetStringWidth and r.right:GetStringWidth() or 0
    rightW = rightW + math.max(58, (type(rw) == "number" and rw or 0) + 10)
  end

  Sk.Font(r.left, size)
  r.left:ClearAllPoints()
  r.left:SetPoint("TOPLEFT", x, -3)
  r.left:SetWidth(W - x - 12 - rightW)
  r.left:SetText(text)
  local c = o.color or S.text or Th.text
  if done then c = Th.dim2 end
  r.left:SetTextColor(c[1], c[2], c[3])
  local h = o.h or (size + 9)
  if o.sub and o.sub ~= "" then
    Sk.Font(r.sub, 10)
    r.sub:ClearAllPoints()
    r.sub:SetPoint("TOPLEFT", x, -(size + 6))
    r.sub:SetWidth(W - x - 14)
    r.sub:SetText(o.sub)
    local sc = S.sub or Th.dim2
    r.sub:SetTextColor(sc[1], sc[2], sc[3])
    r.sub:Show()
    h = h + 13
  else
    r.sub:Hide()
  end
  -- thin progress under each objective (Glass)
  if S.progress and o.frac and not done then
    r.pbg:ClearAllPoints(); r.pbg:SetPoint("TOPLEFT", x, -h); r.pbg:SetSize(W - x - 12, 2); r.pbg:Show()
    r.pfg:SetColorTexture(S.countRight[1], S.countRight[2], S.countRight[3], 1)
    r.pfg:ClearAllPoints(); r.pfg:SetPoint("TOPLEFT", x, -h); r.pfg:SetSize(math.max(1, (W - x - 12) * o.frac), 2); r.pfg:Show()
    h = h + 7
  end
  -- a row with an icon circle (20 px) is never shorter than the circle plus a gap: circles must not touch
  if r.iconBg:IsShown() and not o.h and h < 24 then h = 24 end
  r.q, r.state, r.target, r.hl, r.click = o.q, o.state, o.target, o.hl ~= false, o.click
  r:SetHeight(h)
  r:ClearAllPoints()
  r:SetPoint("TOPLEFT", f.body, "TOPLEFT", 1, y)
  r:Show()
  return y - h - ((o.accent and S.current) and 3 or 0)
end

local function sep(y)
  local S = Sk.Get()
  local r = row()
  local c = S.divider or Th.sep
  r.bgc = c
  r.bg:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
  r.accent:Hide(); r.icon:Hide(); r.iconBg:Hide(); r.boxO:Hide(); r.boxI:Hide(); r.close:Hide(); r.check:Hide()
  r.pill:Hide(); r.pbg:Hide(); r.pfg:Hide(); r.count:SetText("")
  r.left:SetText(""); r.right:SetText(""); r.sub:Hide()
  r.q, r.target, r.hl, r.click = nil, nil, false, nil
  r:SetHeight(1)
  r:ClearAllPoints()
  r:SetPoint("TOPLEFT", f.body, "TOPLEFT", 8, y - 4)
  r:SetWidth(W - 16)
  r:Show()
  return y - 9
end

---------------------------------------------------------------- texts
local function compact(n)
  if n >= 10000 then return (string.format("%.1fk", n / 1000)) end
  if n >= 1000 then return (string.format("%.1fk", n / 1000)) end
  return tostring(math.floor(n + 0.5))
end

local function hm(sec)
  sec = math.floor(sec)
  if sec >= 3600 then return string.format(Tr("%dh %02dm"), math.floor(sec / 3600), math.floor(sec / 60) % 60) end
  return string.format("%dm", math.max(1, math.floor(sec / 60)))
end

local function questName(q, ctx)
  local r, g, b = P.DiffColor(P.Level(q, ctx), ctx.level, ctx.greenRange)
  return Q .. string.format("|cff%02x%02x%02x", r * 255, g * 255, b * 255) .. q.name .. "|r" .. OFFC
end

local DUNGEON_LINES = 5
local VERB = OFA.TT({ kill = "Kill", item = "Collect", obj = "Use", trigger = "Go to" })
-- the game text sometimes already starts with a verb ("Find Aamelia Windfield"): then no verb is added
local OWN_VERB = { Carry = 1, Find = 1, Talk = 1, Speak = 1, Use = 1, Kill = 1, Slay = 1, Collect = 1, Gather = 1, Free = 1,
  Rescue = 1, Defeat = 1, Destroy = 1, Investigate = 1, Locate = 1, Explore = 1, Escort = 1, Protect = 1,
  Light = 1, Place = 1, Plant = 1, Read = 1, Search = 1, Visit = 1, Deliver = 1, Bring = 1, Listen = 1 }
local function verbFor(ob)
  local first = (ob.text or ""):match("^(%a+)")
  if first and OWN_VERB[first] then return "" end
  if ob.buy then return Tr("Buy") end
  -- text from the game: it is already an instruction ("Carry Fillion to safety", "Bonfire lit"), except the two
  -- plain forms "<creature> slain" (-> Kill) and "<item>" (-> Collect)
  if ob.live then
    if ob.t == "kill" then return ob.slain and Tr("Kill") or "" end
    if ob.t == "item" then return Tr("Collect") end
    return ""
  end
  return VERB[ob.t] or ""
end
local OBJ_ICON = { kill = "kill", item = "item", obj = "pin", trigger = "pin" }
local OBJ_COLOR = { kill = Th.NPC, item = Th.ITEM, obj = Th.TEXT, trigger = Th.TEXT }

-- objectives of a quest in progress: from the log (real text and counters) with the type taken from the database
-- objective type as the game reports it (always right; the database order can differ from the game's)
local LIVE_TYPE = { monster = "kill", item = "item", object = "obj", event = "trigger" }

local function objectives(q, ctx)
  local act = ctx.active[q.id]
  local live = act and act.objectives
  local out = {}
  local n = math.max(live and #live or 0, #(q.o or {}))
  for i = 1, n do
    local o = q.o and q.o[i]
    local t = (live and live[i] and LIVE_TYPE[live[i].type]) or (o and o.t) or "kill"
    -- the database entry of the same type (spots, vendor), not just the one at the same position
    if live and live[i] and o and o.t ~= t and q.o then
      for _, oo in ipairs(q.o) do if oo.t == t then o = oo; break end end
    end
    local text, cnt, st
    if live and live[i] then
      text, cnt, st = UI.ObjectiveLine(live[i])
    else
      text, cnt, st = (o and o.name) or "?", "", 0
    end
    local slain = false
    if t == "kill" then
      local stripped = text:gsub("%s+slain$", ""):gsub("%s+killed$", "")
      slain = stripped ~= text
      text = stripped
    end
    -- best match in the database: the objective with the same name (spots on the map, vendor)
    if live and live[i] and q.o then
      for _, oo in ipairs(q.o) do if oo.name and oo.name == text then o = oo; break end end
    end
    out[#out + 1] = { t = t, text = text, cnt = cnt, done = st == 2, live = (live and live[i]) and true or nil, slain = slain, spots = o and o.p, c = o and o.c,
      buy = o and o.buy, vendor = o and o.vendor }
  end
  return out
end

local function spotsOf(q, ctx)
  local list = {}
  for _, ob in ipairs(objectives(q, ctx)) do
    if not ob.done then
      for _, p in ipairs(ob.spots or (ob.c and { ob.c }) or {}) do list[#list + 1] = p end
    end
  end
  return list
end

local function nearestSpot(spots, pos, z)
  local best, bd, bi
  for i, p in ipairs(spots) do
    local d = (pos and pos.z == z) and OFA.Router.dist(pos, { z = z, x = p[1], y = p[2] }) or i
    if not bd or d < bd then best, bd, bi = p, d, i end
  end
  return best, bi
end

---------------------------------------------------------------- building the box
local function arrowGoalFor(it, ctx, pos)
  if it.kind == "abandon" then                        -- done from the quest log, where you are: no direction
    local q = it.q and OFA.Data.quests[it.q]
    return { text = Tr("Abandon ") .. (q and q.name or "a quest"), sub = Tr("Quest log full: open it (L) and abandon") }
  end
  if it.kind == "bind" then return { z = it.z, x = it.x, y = it.y, text = Tr("Set your Hearthstone: ") .. (it.inn or "inn") } end
  if it.kind == "flight" then return { z = it.z, x = it.x, y = it.y, text = Tr("Flight point: ") .. (it.who or Tr("flight master")) } end
  if it.kind == "grind" then return { z = it.z, x = it.x, y = it.y, text = Tr("Grind: ") .. (it.who or "") } end
  if it.kind == "train" then return { z = it.z, x = it.x, y = it.y, text = Tr("Class trainer: ") .. (it.who or "") } end
  if it.kind == "vendor" then return { z = it.z, x = it.x, y = it.y, text = Tr("Merchant: ") .. (it.who or "") } end
  if it.kind == "hearth" then                         -- no walking: use the stone (the button shows it)
    return { text = Tr("Use your Hearthstone"), sub = it.inn and (Tr("back to ") .. it.inn) or nil }
  end
  local q = it.q and OFA.Data.quests[it.q]
  if it.kind == "dungeon" then
    local d = OFA.DungeonById[it.inst]
    return d and { z = d.entrance.z, x = d.entrance.x, y = d.entrance.y, text = Tr("Dungeon: ") .. d.name }
  end
  if not q then return nil end
  if it.kind == "pickup" and q.P and q.s and q.s.drop then
    return { z = q.P.z, x = q.P.x, y = q.P.y, text = (q.s.dk == "obj" and Tr("Open ") or Tr("Kill ")) .. q.s.n .. ": " .. q.s.drop }
  elseif it.kind == "pickup" and q.P then
    return { z = q.P.z, x = q.P.x, y = q.P.y, text = Tr("Pick up ") .. Q .. q.name .. OFFC }
  elseif it.kind == "turnin" and q.F then
    return { z = q.F.z, x = q.F.x, y = q.F.y, text = Tr("Turn in ") .. Q .. q.name .. OFFC }
  elseif it.kind == "objective" then
    local spots = spotsOf(q, ctx)
    local first
    for _, ob in ipairs(objectives(q, ctx)) do if not ob.done then first = ob; break end end
    local text = first and ((verbFor(first) ~= "" and (verbFor(first) .. " ") or "") .. first.text) or q.name
    if #spots > 0 and q.oz then
      local sp, si = nearestSpot(spots, pos, q.oz)
      return { z = q.oz, x = sp[1], y = sp[2], text = text, spots = spots, spot = si }
    end
    local pt = q.O or q.P
    return pt and { z = pt.z, x = pt.x, y = pt.y, text = text }
  end
end

local lastGoalKey, lastMarkKey

-- the quests the saved route finishes (turn-in or dungeon run), cached per route; nil if there is no route
local rqRoute, rqSet
local function routeQuests()
  local route = OFA.Route and OFA.Route.Get()
  if not route then return nil end
  if route ~= rqRoute then
    rqRoute, rqSet = route, {}
    for _, r in ipairs(route.steps) do
      if r[1] == "turnin" or r[1] == "objective" or r[1] == "pickup" then rqSet[r[2]] = true
      elseif r[1] == "dungeon" then for _, d in ipairs(r[11] or {}) do rqSet[d] = true end end
    end
  end
  return rqSet
end

-- the arrow follows the current item of the stop (also with the box collapsed: the arrow never goes stale)
local function updateArrow(stop, ctx, pos, current)
  local goalItem = current
  if not goalItem then
    for _, it in ipairs(stop.items) do if not G.ItemDone(it, ctx) then goalItem = it; break end end
  end
  local goal = goalItem and arrowGoalFor(goalItem, ctx, pos) or { z = stop.z, x = stop.x, y = stop.y, text = stop.title }
  local gk = tostring(goal.z) .. (goal.text or "") .. tostring(goalItem and goalItem.q)
  if gk ~= lastGoalKey or not OFA.Arrow.HasGoal() then       -- also when the goal was cleared (box hidden and shown)
    lastGoalKey = gk
    OFA.Arrow.SetGoal(goal)
  end
end

function UI.Refresh()
  if not f then return end
  local plan, ctx = OFA.plan, OFA.ctx
  used = 0
  if not (plan and ctx) then
    for _, r in ipairs(rows) do r:Hide() end
    return
  end
  local pos = OFA.GetPlayerPos()
  local stop, idx = G.Shown()
  local zoneN = stop and OFA.Zones[stop.z]
  do
    local S = Sk.Get()
    local t = zoneN and zoneN.name or "SousouPath"
    if S.upper then t = t:upper() end
    if zoneN and S.range then t = t .. "  " .. Th.DIM .. zoneN.min .. "-" .. zoneN.max .. "|r"
    elseif zoneN and not S.upper and not S.titleFont then t = string.format("%s (%d-%d)", t, zoneN.min, zoneN.max) end
    f.title:SetText(t)
  end
  local y = -2

  if not f.collapsed then
    -- flight points the route did not count on: one line, click = recalculate, x = no thanks
    if OFA.flightsNew and #OFA.flightsNew > 0 and not (OFA.Route and OFA.Route.building) then
      y = put(y, { icon = "chevron", iconColor = Th.gold, text = Tr("New flight points: recalculate the route"),
        sub = table.concat(OFA.flightsNew, ", ", 1, math.min(3, #OFA.flightsNew)) .. (#OFA.flightsNew > 3 and ", ..." or "") .. Tr("  \194\183  click"),
        bg = Th.nearBg, close = "flights", click = function() OFA.flightsNew = nil; OFA.Route.Rebuild(Tr("new flight points")) end })
    end
    -- detour (nearby services)
    local dt = OFA.Arrow.GetDetour()
    if dt then
      local dd = pos and pos.z == dt.z and OFA.Router.dist(pos, dt) or nil
      y = put(y, { icon = "pin", iconColor = Th.npc, text = Th.NPC .. dt.name .. "|r", sub = Tr("Detour: ") .. (G.SERVICE_LABEL[dt.kind] or "") .. (dt.sub and (" - " .. dt.sub) or ""),
        right = dd and string.format("%d yd", dd) or nil, bg = Th.nearBg, close = "detour", target = dt })
    end

    if plan.capped then
      y = put(y, { text = Tr("Max level"), color = Th.dim, sub = L.capped })
    elseif not stop then
      y = put(y, { text = U.count(ctx.zones) == 0 and L.unsupported or L.no_step, color = Th.dim })
    else
      -- one line per action, checkbox on the right (like a guide step). No title row: the arrow shows where to go.
      local here = pos and pos.z == stop.z
      local function whereText(pt)
        if not (pt and pos and pos.z == pt.z) then return nil end
        local d = OFA.Router.dist(pos, pt)
        if not d or d > 1e8 then return nil end
        return string.format(Tr("%d yd %s"), d, OFA.Hints.Compass(pos, pt))
      end
      -- objectives: distance to the NEAREST spot still to do (not to the centre of the area)
      local function whereObj(q)
        if not (pos and q.oz and pos.z == q.oz) then return nil end
        local best, bp
        for _, p in ipairs(spotsOf(q, ctx)) do
          local d = OFA.Router.dist(pos, { z = q.oz, x = p[1], y = p[2] })
          if not best or d < best then best, bp = d, p end
        end
        if not best then return whereText(q.O) end
        if best <= 60 then return Tr("you are in the area") end
        return string.format(Tr("%d yd %s"), best, OFA.Hints.Compass(pos, { z = q.oz, x = bp[1], y = bp[2] }))
      end

      -- death skip (up to level 10): the graveyard where you come back is much closer to the stop than you are
      if pos and here and stop.x and stop.class ~= "hearth" and stop.class ~= "abandon" then
        local ds, _, walk = OFA.Router.DeathSkipFor(ctx.level or 1, pos, { z = stop.z, x = stop.x, y = stop.y })
        if ds then
          y = put(y, { icon = "kill", iconColor = { 0.75, 0.75, 0.80 }, size = 12,
            text = Tr("Faster: die and release, you come back at the graveyard near the stop") .. Th.DIM .. " (" .. Tr("no penalty up to level 10") .. ")|r",
            right = "~" .. hm(ds) .. Th.DIM .. " / " .. hm(walk) .. "|r", rightColor = Th.dim, hl = false,
            target = { z = stop.z, x = stop.x, y = stop.y } })
        end
      end
      -- travel if the stop is in another zone: a single line
      if pos and not here and stop.class ~= "hearth" and stop.class ~= "abandon" then
        local j = OFA.Router.Journey(pos.z, stop.z)
        -- a class teleport (mage, druid) when it beats the trip
        local tp, tpName = OFA.Router.TeleportFor(ctx, pos.z, stop.z)
        -- going there directly: on foot / by boat, or flying when both zones have a flight master
        local direct = j and j.seconds or nil
        local fly = OFA.Router.FlightTime and OFA.Router.FlightTime(pos.z, stop.z)
        if fly and (not direct or fly < direct) then direct = fly end
        if tp and tpName and (not direct or tp * 1.15 < direct) then
          y = put(y, { icon = "chevron", iconColor = { 0.55, 0.80, 1.00 }, size = 12,
            text = tpName .. Th.DIM .. Tr(", then to ") .. (zoneN and zoneN.name or "?") .. "|r",
            right = "~" .. hm(tp), rightColor = Th.dim, hl = false, target = { z = stop.z, x = stop.x, y = stop.y } })
          j = nil
        end
        if j and #j.zones > 1 then
          local via = {}
          for i = 1, #j.modes do
            local m = j.modes[i]
            if m and m ~= "walk" then via[#via + 1] = OFA.Hints.MODE[m] end
          end
          y = put(y, { icon = "chevron", iconColor = Th.gold, size = 12,
            text = Tr("Travel to ") .. (zoneN and zoneN.name or "?") .. (#via > 0 and (Th.DIM .. "  (" .. table.concat(via, ", ") .. ")|r") or ""),
            right = "~" .. hm(j.seconds), rightColor = Th.dim, hl = false, target = { z = stop.z, x = stop.x, y = stop.y } })
        end
      end

      local current, lastWho, abandonHead
      for _, it in ipairs(stop.items) do
        local q = it.q and OFA.Data.quests[it.q]
        local done = G.ItemDone(it, ctx)
        local isCurrent = (not done) and (not current) and idx == 1
        if isCurrent then current = it end
        local dimc = done and Th.dim2 or nil
        if it.kind == "pickup" and q and q.s and q.s.drop then
          -- a quest started by an item: get the item (kill the creature / open the object), then use it
          lastWho = nil
          local pt = q.P
          y = put(y, { icon = q.s.dk == "obj" and "pin" or "kill", iconColor = q.s.dk == "obj" and Th.gold or Th.npc,
            text = (q.s.dk == "obj" and Tr("Open ") or Tr("Kill ")) .. Th.NPC .. (q.s.n or "?") .. "|r", size = 13,
            right = whereText(pt), hl = false, target = pt })
          y = put(y, { indent = 19, text = string.format(Tr("Loot \"%s\" and use it: %s"), q.s.drop, questName(q, ctx)), color = dimc,
            box = done, accent = isCurrent, q = q, state = "todo", target = pt })
        elseif (it.kind == "pickup" or it.kind == "turnin") and q then
          local who = it.kind == "pickup" and (q.s and q.s.n) or (q.f and q.f.n)
          local pt = it.kind == "pickup" and q.P or q.F
          if who and who ~= lastWho then
            lastWho = who
            y = put(y, { icon = "npc", iconColor = Th.npc, text = Tr("Talk to ") .. Th.NPC .. who .. "|r", size = 13,
              right = whereText(pt), hl = false, target = pt })
          end
          y = put(y, { indent = 19, text = (it.kind == "pickup" and Tr("Accept ") or Tr("Turn in ")) .. questName(q, ctx), color = dimc,
            box = done, accent = isCurrent, q = q, state = it.kind == "pickup" and "todo" or "ready", target = pt })
        elseif it.kind == "objective" and q then
          lastWho = nil
          local obs = objectives(q, ctx)
          for k, ob in ipairs(obs) do
            local fin = done or ob.done
            local cc = OBJ_COLOR[ob.t] or Th.TEXT
            local verb = verbFor(ob)
            local text = (verb ~= "" and (verb .. " ") or "") .. (fin and ob.text or (cc .. ob.text .. "|r"))
            local have, need = (ob.cnt or ""):match("^(%d+)/(%d+)$")
            local frac = have and tonumber(need) > 0 and (tonumber(have) / tonumber(need)) or nil
            local subt
            if k == #obs and not fin then
              local w = isCurrent and whereObj(q) or nil
              subt = q.name .. ((ob.buy and ob.vendor) and (Tr("  \194\183  from ") .. ob.vendor) or "") .. (w and ("  \194\183  " .. w) or "")
            end
            local ic = (ob.t == "kill" and Th.npc) or (ob.t == "item" and Th.item) or Th.gold
            y = put(y, { icon = OBJ_ICON[ob.t] or "pin", iconColor = fin and Th.green or ic, text = text,
              count = (ob.cnt ~= "" and ob.cnt) or nil, frac = frac,
              sub = subt, box = fin, accent = isCurrent and k == 1, q = q, state = "doing", target = q.O })
          end
        elseif it.kind == "bind" then
          lastWho = nil
          local inn = { z = it.z, x = it.x, y = it.y }
          y = put(y, { icon = "npc", iconColor = Th.npc, text = Tr("Talk to ") .. Th.NPC .. (it.inn or Tr("the innkeeper")) .. "|r", size = 13,
            right = whereText(inn), hl = false, target = inn })
          y = put(y, { indent = 19, text = Tr("Set your Hearthstone here"), color = dimc, box = done, accent = isCurrent,
            sub = Tr("the route comes back here later"), target = inn })
        elseif it.kind == "flight" then
          lastWho = nil
          local fmp = { z = it.z, x = it.x, y = it.y }
          y = put(y, { icon = "npc", iconColor = Th.npc, text = Tr("Talk to ") .. Th.NPC .. (it.who or Tr("the flight master")) .. "|r", size = 13,
            right = whereText(fmp), hl = false, target = fmp })
          y = put(y, { indent = 19, text = Tr("Unlock the flight point"), color = dimc, box = done, accent = isCurrent,
            sub = Tr("the route flies from here later"), target = fmp })
        elseif it.kind == "grind" then
          lastWho = nil
          local np = { z = it.z, x = it.x, y = it.y }
          y = put(y, { icon = "kill", iconColor = Th.npc, text = Tr("Kill ") .. Th.NPC .. (it.who or "") .. "|r", size = 13,
            right = whereText(np), hl = false, target = np })
          y = put(y, { indent = 19, text = it.name, color = dimc, box = done, accent = isCurrent,
            sub = Tr("faster here than the trip to the next quests"), target = np })
        elseif it.kind == "train" or it.kind == "vendor" then
          lastWho = nil
          local np = { z = it.z, x = it.x, y = it.y }
          local hunter = it.kind == "vendor" and OFA.ctx and OFA.ctx.classID == 3
          y = put(y, { icon = "npc", iconColor = Th.npc, text = Tr("Talk to ") .. Th.NPC .. (it.who or "") .. "|r", size = 13,
            right = whereText(np), hl = false, target = np })
          y = put(y, { indent = 19, text = it.name, color = dimc, box = done, accent = isCurrent,
            sub = it.kind == "train" and Tr("new spells are waiting: don't fall behind")
              or (hunter and Tr("sell the loot and repair; food, water and arrows from the merchants here")
                or Tr("sell the loot and repair; food and water from the merchants here")),
            target = np })
        elseif it.kind == "abandon" and q then
          lastWho = nil
          if not abandonHead then
            abandonHead = true
            y = put(y, { icon = "chevron", iconColor = Th.dim, text = Tr("Quest log full: abandon"), size = 13, hl = false,
              sub = Tr("grey or out of the way: no longer worth a slot") })
          end
          y = put(y, { indent = 19, text = Tr("Abandon ") .. questName(q, ctx), color = dimc, box = done, accent = isCurrent,
            q = q, state = "doing" })
        elseif it.kind == "hearth" then
          lastWho = nil
          y = put(y, { icon = "chevron", iconColor = done and Th.green or { 0.55, 0.80, 1.00 }, text = Tr("Use your Hearthstone"), size = 13,
            color = dimc, box = done, accent = isCurrent, sub = it.inn and (Tr("back to ") .. it.inn .. Tr(", faster than the trip")) or nil,
            hl = false })
        elseif it.kind == "dungeon" then
          -- dungeon: entrance on top, then the objectives of its quests (max DUNGEON_LINES lines, the rest summed up)
          lastWho = nil
          local d = OFA.DungeonById[it.inst]
          local ent = d and d.entrance
          local qs = it.quests or {}
          y = put(y, { icon = "chevron", iconColor = done and Th.green or { 1, 0.55, 0.3 }, text = Tr("Enter ") .. it.name, size = 13,
            color = dimc, right = whereText(ent), sub = string.format(Tr("%d %s  \194\183  group needed"), #qs, #qs == 1 and Tr("quest") or Tr("quests")),
            box = done or nil, accent = isCurrent, hl = false, target = ent })
          local shown, more = 0, 0
          for _, qid in ipairs(qs) do
            local q = OFA.Data.quests[qid]
            if q then
              local act = ctx.active[qid]
              if ctx.completed[qid] then
                -- turned in already: nothing to show
              elseif not act then
                if shown < DUNGEON_LINES then
                  y = put(y, { indent = 19, text = Tr("Pick up ") .. questName(q, ctx) .. " first", size = 11, color = Th.dim,
                    sub = q.s and q.s.n or nil, q = q, state = "todo", target = q.P })
                  shown = shown + 1
                else more = more + 1 end
              else
                local obs = objectives(q, ctx)
                for k, ob in ipairs(obs) do
                  if shown < DUNGEON_LINES then
                    local fin = act.complete or ob.done
                    local have, need = (ob.cnt or ""):match("^(%d+)/(%d+)$")
                    local cc = OBJ_COLOR[ob.t] or Th.TEXT
                    local ic = (ob.t == "kill" and Th.npc) or (ob.t == "item" and Th.item) or Th.gold
                    y = put(y, { indent = 19, icon = OBJ_ICON[ob.t] or "pin", iconColor = fin and Th.green or ic, size = 11,
                      text = (verbFor(ob) ~= "" and (verbFor(ob) .. " ") or "") .. (fin and ob.text or (cc .. ob.text .. "|r")),
                      count = (ob.cnt ~= "" and ob.cnt) or nil, frac = have and tonumber(need) > 0 and (tonumber(have) / tonumber(need)) or nil,
                      sub = (k == #obs and not fin) and q.name or nil, box = fin, q = q, state = "doing" })
                    shown = shown + 1
                  else more = more + 1 end
                end
              end
            end
          end
          if more > 0 then
            y = put(y, { indent = 19, text = string.format(Tr("+%d more"), more), size = 10, color = Th.dim2, hl = false })
          end
        end
      end

      -- markers over the NPCs and mobs of this stop (shown on their nameplates when you are near)
      if idx == 1 and OFA.Marks then
        local mn, mm, keys = {}, {}, {}
        for _, it in ipairs(stop.items) do
          if not G.ItemDone(it, ctx) then
            local q = it.q and OFA.Data.quests[it.q]
            local function npc(name, p)
              if name and p and not mn[name] then mn[name] = { z = p.z, x = p.x, y = p.y }; keys[#keys + 1] = "n" .. name end
            end
            if it.kind == "pickup" and q and q.s and q.s.drop then
              if q.s.dk ~= "obj" and q.s.n and not mm[q.s.n] then mm[q.s.n] = true; keys[#keys + 1] = "m" .. q.s.n end
            elseif it.kind == "pickup" and q then npc(q.s and q.s.n, q.P)
            elseif it.kind == "turnin" and q then npc(q.f and q.f.n, q.F)
            elseif it.kind == "bind" then npc(it.inn, it)
            elseif it.kind == "flight" or it.kind == "train" or it.kind == "vendor" then npc(it.who, it)
            elseif it.kind == "grind" and it.who and not mm[it.who] then mm[it.who] = true; keys[#keys + 1] = "m" .. it.who
            elseif it.kind == "objective" and q then
              for _, ob in ipairs(objectives(q, ctx)) do
                if not ob.done and ob.t == "kill" and ob.text and not mm[ob.text] then mm[ob.text] = true; keys[#keys + 1] = "m" .. ob.text end
              end
            end
          end
        end
        local mk = table.concat(keys, "|")
        if mk ~= lastMarkKey then lastMarkKey = mk; OFA.Marks.Set(mn, mm) end
      end

      -- arrow: on the current objective of the stop
      updateArrow(stop, ctx, pos, current)

      -- your quests: what you already accepted and is not in the stop shown (so "and then?" is always answered)
      if idx == 1 then
        local shownQ = {}
        -- a quest counts as shown only if the stop still has something to do for it (a ticked "Accept" does not)
        for _, it in ipairs(stop.items) do
          if it.q and not (it.kind == "pickup" and G.ItemDone(it, ctx)) then shownQ[it.q] = true end
        end
        local order = {}
        for k, st in ipairs(plan.steps or {}) do if st.q and not order[st.q] then order[st.q] = k end end
        -- quests of your log that the whole route never finishes (e.g. a dungeon it does not run): said so
        local onRoute = routeQuests()
        local mine = {}
        for id, a in pairs(ctx.active) do
          local q = OFA.Data.quests[id]
          if q and not shownQ[id] then
            local off = onRoute and not onRoute[id] or false
            mine[#mine + 1] = { q = q, ready = a.complete, off = off, k = (off and 20000 or 0) + (order[id] or 9999) }
          end
        end
        table.sort(mine, function(a, b)
          if a.k ~= b.k then return a.k < b.k end
          return a.q.id < b.q.id
        end)
        if #mine > 0 then
          y = sep(y)
          y = put(y, { text = string.format(Tr("IN YOUR QUEST LOG  (%d)"), #mine), size = 10, color = Th.dim2, hl = false })
          for i = 1, math.min(IN_PROGRESS_LINES, #mine) do
            local m, q = mine[i], mine[i].q
            if m.off then
              y = put(y, { icon = "pin", iconColor = Th.dim2, size = 11, text = questName(q, ctx), color = Th.dim,
                sub = q.inst and Tr("dungeon not in your route") or Tr("not on your route"), q = q, state = m.ready and "ready" or "doing",
                target = m.ready and q.F or (q.O or q.F) })
            elseif m.ready then
              y = put(y, { icon = "turnin", iconColor = Th.green, size = 11, text = questName(q, ctx),
                right = Tr("turn in"), rightColor = Th.green, q = q, state = "ready", target = q.F })
            else
              local todo
              for _, ob in ipairs(objectives(q, ctx)) do
                if not ob.done then todo = ob; break end
              end
              local what = todo and ((verbFor(todo) ~= "" and (verbFor(todo) .. " ") or "") .. todo.text) or nil
              y = put(y, { icon = (todo and OBJ_ICON[todo.t]) or "pin", iconColor = Th.dim, size = 11, text = questName(q, ctx),
                sub = what, right = (todo and todo.cnt ~= "" and todo.cnt) or nil, rightColor = Th.dim,
                q = q, state = "doing", target = q.O or q.F })
            end
          end
          if #mine > IN_PROGRESS_LINES then
            y = put(y, { text = string.format(Tr("+%d more  \194\183  /sp for the list"), #mine - IN_PROGRESS_LINES), size = 10, color = Th.dim2, hl = false })
          end
        end
      end

      -- while you're here (optional, off by default: it competes with the step)
      if idx == 1 and SousouPathDB and SousouPathDB.nearby then
        local near = G.Nearby(ctx, pos)
        if #near > 0 then
          y = sep(y)
          for _, n in ipairs(near) do
            local q = n.q
            local text, icon
            if n.kind == "turnin" then
              icon, text = "turnin", Tr("Turn in ") .. questName(q, ctx)
            else
              icon = OBJ_ICON[n.kind] or "pin"
              local nv = verbFor({ t = n.kind, text = n.text })
              text = (nv ~= "" and (nv .. " ") or "") .. n.text .. ((n.have and n.need) and (" " .. n.have .. "/" .. n.need) or "")
            end
            y = put(y, { icon = icon, iconColor = Th.dim, text = text, size = 11, color = Th.dim,
              right = string.format("%d yd", n.dist), close = q.id, q = q,
              state = n.kind == "turnin" and "ready" or "doing", target = n.pt })
          end
        end
      end

      -- quest log almost full: which old quests can go (grey and not used by the route). Not when the route
      -- already has its own "abandon" steps coming (one instruction, not two)
      local abandonSoon = false
      for k = 1, math.min(12, #(plan.steps or {})) do if plan.steps[k].kind == "abandon" then abandonSoon = true end end
      if idx == 1 and not abandonSoon and ctx.logMax and ctx.logUsed and ctx.logUsed >= ctx.logMax - 1 then
        local old = UI.OldQuests(ctx, plan)
        local names = {}
        for i = 1, math.min(2, #old) do names[i] = old[i].name end
        y = put(y - 2, { icon = "pin", iconColor = { 1, 0.55, 0.3 }, size = 11, color = { 1, 0.72, 0.45 },
          text = string.format(Tr("Quest log %d/%d"), ctx.logUsed, ctx.logMax),
          sub = #old > 0 and (Tr("Abandon old quests: ") .. table.concat(names, ", ") .. (#old > 2 and string.format(" +%d", #old - 2) or ""))
            or Tr("Full: the route will not pick up new quests until you free some slots"), hl = false })
      end

      -- next stop: one dim line
      if idx == 1 then
        local nxt = G.Next()
        if nxt then
          y = put(y - 2, { text = Tr("Next: ") .. nxt.title, size = 11, color = Th.dim2,
            target = { z = nxt.z, x = nxt.x, y = nxt.y } })
        end
      end
    end

    -- pace and level bar
    local S = Sk.Get()
    y = sep(y)
    local now = GetTime and GetTime() or 0
    -- time to the next level: at your real pace once it is measured (a few minutes of play), otherwise the route's
    -- own estimate (the same as the wizard and the window). The XP/h shown is the one the time comes from.
    local secs, rate, est = G.TimeToLevel(plan, ctx, ctx.level + 1, now)
    if not rate and plan.seconds and plan.seconds > 0 then
      est, rate = true, (plan.xp * (1 + (OFA.Router.MOB_XP_FACTOR or 0))) / plan.seconds * 3600
    end
    local parts = {}
    if OFA.Route and OFA.Route.building then
      parts[#parts + 1] = Tr("Recalculating your route...") .. string.format(" %d%%", math.floor((OFA.Route.Progress() or 0) * 100))
    elseif rate and rate > 0 and not plan.capped then
      parts[#parts + 1] = (est and "~" or "") .. compact(rate) .. " XP/h"
      if secs then parts[#parts + 1] = hm(secs) .. Tr(" to lvl ") .. (ctx.level + 1) end
    end
    local frac = (ctx.xpMax and ctx.xpMax > 0) and math.min(1, (ctx.xp or 0) / ctx.xpMax) or 0
    local B = S.bar
    local bw = W - 24
    local by = y - 4
    -- bar first, text below (all styles)
    if B.edge then
      f.barEdge:Color(B.edge); f.barEdge:Place(f.body, "TOPLEFT", 11, by + 1, bw + 2, B.h + 2, false); f.barEdge:Show()
    else
      f.barEdge:Hide()
    end
    f.barBgP:Color(B.bg); f.barBgP:Place(f.body, "TOPLEFT", 12, by, bw, B.h, B.round); f.barBgP:Show()
    f.barP:Color(B.color)
    if frac > 0 then f.barP:Place(f.body, "TOPLEFT", 12, by, math.max(B.round and B.h or 1, bw * frac), B.h, B.round); f.barP:Show() else f.barP:Hide() end
    for i, t in ipairs(f.ticks) do
      if B.ticks then
        t:ClearAllPoints(); t:SetPoint("TOPLEFT", f.body, "TOPLEFT", 12 + math.floor(bw * i / 10), by); t:SetSize(1, B.h); t:Show()
      else
        t:Hide()
      end
    end
    local ty = by - B.h - 5
    f.info:SetText(table.concat(parts, "  \194\183  "))
    Sk.Font(f.info, 10)
    local ic = S.sub or Th.dim2
    f.info:SetTextColor(ic[1], ic[2], ic[3])
    f.info:ClearAllPoints()
    f.info:SetPoint("TOPLEFT", f.body, "TOPLEFT", 12, ty)
    f.pct:SetText(string.format("%d%%", frac * 100))
    Sk.Font(f.pct, 10)
    f.pct:ClearAllPoints()
    f.pct:SetPoint("TOPRIGHT", f.body, "TOPRIGHT", -12, ty)
    f.info:Show(); f.pct:Show(); f.paceIcon:Hide()
    y = ty - 18
  else
    f.info:Hide(); f.paceIcon:Hide(); f.pct:Hide(); f.barBgP:Hide(); f.barP:Hide(); f.barEdge:Hide()
    for _, t in ipairs(f.ticks) do t:Hide() end
  end

  for i = used + 1, #rows do rows[i]:Hide() end
  if f.collapsed and stop and not plan.capped then updateArrow(stop, ctx, pos) end
  local bodyH = f.collapsed and 0 or -y
  f.body:SetHeight(math.max(1, bodyH))
  f:SetHeight(34 + bodyH)
  if f.collapsed then f.body:Hide() else f.body:Show() end
  -- quest item button next to the box: for the stop you are on (not the one you are browsing)
  if OFA.UseItem then OFA.UseItem.Update(G.List()[1], plan, ctx) end
end

---------------------------------------------------------------- "..." menu
local menu
local function menuButton(text, y, onClick, sub)
  local b = CreateFrame("Button", nil, menu)
  b:SetSize(190, 18)
  b:SetPoint("TOPLEFT", 6, y)
  b.hl = solid(b, "BACKGROUND", { 1, 1, 1, 0 })
  b.hl:SetAllPoints()
  b.t = fs(b, 11)
  b.t:SetPoint("LEFT", 6, 0)
  b.t:SetText(text)
  if sub then b.t:SetTextColor(Th.dim[1], Th.dim[2], Th.dim[3]) end
  b:SetScript("OnEnter", function() b.hl:SetColorTexture(1, 1, 1, 0.06) end)
  b:SetScript("OnLeave", function() b.hl:SetColorTexture(1, 1, 1, 0) end)
  b:SetScript("OnClick", function() menu:Hide(); onClick() end)
  return b
end

local function buildMenu()
  menu = CreateFrame("Frame", "SousouPathMenu", UIParent, "BackdropTemplate")
  menu:SetFrameStrata("DIALOG")
  if menu.SetBackdrop then
    menu:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    menu:SetBackdropColor(Th.bg[1], Th.bg[2], Th.bg[3], 0.98)
    menu:SetBackdropBorderColor(Th.edge[1], Th.edge[2], Th.edge[3], 1)
  end
  local y = -6
  menuButton(Tr("Skip this stop"), y, function() SlashCmdList["SOUSOUPATH"]("skip") end); y = y - 19
  menuButton(Tr("Mark this stop on the map"), y, function()
    local st = G.Shown()
    if st then OFA.Arrow.PointTo(st) end
  end); y = y - 19
  local nearB = menuButton(Tr("Show nearby objectives"), y, function()
    SousouPathDB.nearby = not SousouPathDB.nearby
    UI.Refresh()
  end); y = y - 19
  local line0 = solid(menu, "ARTWORK", Th.sep)
  line0:SetPoint("TOPLEFT", 10, y - 3)
  line0:SetSize(186, 1)
  y = y - 10
  local head = fs(menu, 10)
  head:SetPoint("TOPLEFT", 12, y)
  head:SetText(Tr("NEARBY SERVICES"))
  head:SetTextColor(Th.gold[1], Th.gold[2], Th.gold[3])
  y = y - 16
  for _, kind in ipairs(G.SERVICE_ORDER) do
    menuButton(G.SERVICE_LABEL[kind], y, function()
      local ctx = OFA.ctx
      local pos = OFA.GetPlayerPos()
      local s = ctx and G.NearestService(kind, ctx, pos)
      if s then
        OFA.Arrow.Detour(s)
      else
        OFA.Say(Tr("no known ") .. G.SERVICE_LABEL[kind]:lower() .. " nearby")
      end
    end)
    y = y - 19
  end
  local line = solid(menu, "ARTWORK", Th.sep)
  line:SetPoint("TOPLEFT", 10, y - 3)
  line:SetSize(186, 1)
  y = y - 8
  menuButton(Tr("Open the route"), y, function() OFA.Window.Toggle("route") end); y = y - 19
  menuButton(Tr("Options"), y, function() OFA.Window.Toggle("options") end); y = y - 19
  menuButton(Tr("Hide the box"), y, function() UI.Hide() end); y = y - 19
  menu:SetSize(202, -y + 6)
  menu:Hide()
  menu:SetScript("OnShow", function(self)
    nearB.t:SetText(((SousouPathDB and SousouPathDB.nearby) and Tr("Hide") or Tr("Show")) .. Tr(" nearby objectives"))
    self.t = 0
    self:SetScript("OnUpdate", function(m, el)
      m.t = m.t + el
      if m.t > 0.5 and not m:IsMouseOver() and not (f.more and f.more:IsMouseOver()) then m:Hide() end
    end)
  end)
end

---------------------------------------------------------------- creation
local function savePos(self)
  local l, t = self:GetLeft(), self:GetTop()
  if type(l) == "number" and type(t) == "number" and SousouPathDB then SousouPathDB.pos = { "TOPLEFT", "BOTTOMLEFT", l, t } end
end

function UI.Create()
  if f then return f end
  f = CreateFrame("Frame", "SousouPathFrame", UIParent, "BackdropTemplate")
  f:SetSize(W, 120)
  f:SetFrameStrata("MEDIUM")
  f:SetClampedToScreen(true)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function(self) if not (SousouPathDB and SousouPathDB.locked) then self:StartMoving() end end)
  f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); savePos(self); if OFA.UseItem then OFA.UseItem.Follow() end end)
  -- frame pieces for every style; UI.ApplySkin shows the ones of the chosen style
  f.sk = {
    shadow = Sk.Slice(f, "BACKGROUND", -8, "shadow", 64, 24, 14),
    fill = Sk.Round(f, "BACKGROUND", -7),
    parch = f:CreateTexture(nil, "BACKGROUND"),
    line = Sk.RoundLine(f, "BORDER", 1),
    frame = Sk.Slice(f, "BORDER", 2, "frame_b", 64, 16, 2),
  }
  f.sk.parch:SetDrawLayer("BACKGROUND", -6)
  f.sk.parch:SetTexture(Sk.M("parchment"))
  f.sk.parch:SetPoint("TOPLEFT", 3, -3)
  f.sk.parch:SetPoint("BOTTOMRIGHT", -3, 3)
  local pos = SousouPathDB and SousouPathDB.pos
  f:ClearAllPoints()
  if pos and pos[1] == "TOPLEFT" then f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", pos[3], pos[4])
  else f:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -40, -220) end

  -- header (tab): click = collapse / expand
  f.head = CreateFrame("Button", nil, f)
  f.head:SetPoint("TOPLEFT", 1, -1)
  f.head:SetPoint("TOPRIGHT", -1, -1)
  f.head:SetHeight(28)
  f.head.fill = Sk.Round(f, "BACKGROUND", -5, true)
  f.head.line = solid(f.head, "ARTWORK", Th.gold)
  f.head.line:SetHeight(1)
  f.head.diamond = f.head:CreateTexture(nil, "OVERLAY")
  f.head.diamond:SetTexture(Sk.M("diamond"))
  f.head.diamond:SetSize(9, 9)
  f.head.diamond:SetPoint("CENTER", f.head, "BOTTOM", 0, 0)
  f.head.icon = f.head:CreateTexture(nil, "ARTWORK")
  f.head.icon:SetSize(11, 11)
  f.head.icon:SetPoint("LEFT", 9, 0)
  Th.SetIcon(f.head.icon, "chevron", Th.gold)
  f.title = fs(f.head, 11)
  f.title:SetPoint("LEFT", 26, 0)
  f.title:SetWidth(W - 70)
  f.head:RegisterForDrag("LeftButton")
  f.head:SetScript("OnDragStart", function() if not (SousouPathDB and SousouPathDB.locked) then f:StartMoving() end end)
  f.head:SetScript("OnDragStop", function() f:StopMovingOrSizing(); savePos(f); if OFA.UseItem then OFA.UseItem.Follow() end end)
  f.head:SetScript("OnClick", function()
    f.collapsed = not f.collapsed
    if SousouPathDB then SousouPathDB.collapsed = f.collapsed end
    UI.Refresh()
  end)

  -- the "..." menu in the header bar (skip, marker, services, window). No stop counter: the route is fixed and the
  -- box always shows the stop you are on.
  f.more = iconButton(f.head, 22, function()
    if not menu then buildMenu() end
    if menu:IsShown() then menu:Hide() else
      menu:ClearAllPoints()
      menu:SetPoint("TOPRIGHT", f.more, "BOTTOMRIGHT", 0, -2)
      menu:Show()
    end
  end, "...")
  f.more:SetPoint("RIGHT", -4, 0)
  local hl = f.head:GetFrameLevel()
  if type(hl) == "number" then f.more:SetFrameLevel(hl + 2) end

  f.body = CreateFrame("Frame", nil, f)
  f.body:SetPoint("TOPLEFT", 0, -34)
  f.body:SetPoint("TOPRIGHT", 0, -34)
  f.body:SetHeight(1)

  f.info = fs(f.body, 10)
  f.info:SetWidth(W - 40)
  f.info:SetTextColor(Th.dim2[1], Th.dim2[2], Th.dim2[3])
  f.paceIcon = f.body:CreateTexture(nil, "ARTWORK")
  f.paceIcon:SetSize(11, 11)
  Th.SetIcon(f.paceIcon, "chevron", Th.dim2)
  f.barEdge = Sk.Pill(f.body, "BORDER")
  f.barBgP = Sk.Pill(f.body, "ARTWORK")
  f.barP = Sk.Pill(f.body, "OVERLAY")
  f.ticks = {}
  for i = 1, 9 do f.ticks[i] = solid(f.body, "OVERLAY", { 0.23, 0.16, 0.08, 1 }) end
  f.pct = fs(f.body, 10)
  f.pct:SetJustifyH("RIGHT")
  f.pct:SetTextColor(Th.dim[1], Th.dim[2], Th.dim[3])

  f.collapsed = SousouPathDB and SousouPathDB.collapsed or false
  -- distances and "while you're here": one update per second, only if the box is visible
  f.acc = 0
  f:SetScript("OnUpdate", function(self, el)
    self.acc = self.acc + el
    if self.acc >= 1 then
      self.acc = 0
      -- distances change only when you move: standing still (in town, AFK) there is nothing to redraw.
      -- Quest, log and route changes redraw the box by themselves (events).
      local p = OFA.GetPlayerPos()
      local key = p and (p.z .. ":" .. math.floor(p.x * 5) .. ":" .. math.floor(p.y * 5)) or "?"
      key = key .. ":" .. (OFA.recomputes or 0) .. ":" .. (OFA.lightRefreshes or 0)
      if key ~= self.lastKey then
        self.lastKey = key
        UI.Refresh()
      end
      if OFA.Marks then OFA.Marks.Update() end
    end
  end)

  OFA.Arrow.Anchor(f)
  if SousouPathDB and SousouPathDB.shown == false then f:Hide() end
  UI.ApplySkin()
  return f
end

-- frame, header and fonts of the chosen style (the rows follow the style at every refresh)
function UI.ApplySkin()
  if not f then return end
  local S = Sk.Get()
  local k = f.sk
  local r = S.radius or 0
  if S.shadow then k.shadow:Color({ 0, 0, 0, 0.6 }); k.shadow:Show() else k.shadow:Hide() end
  if S.parchment then
    k.fill:Hide()
    local c = S.parchment
    k.parch:SetVertexColor(c[1], c[2], c[3], c[4] or 1); k.parch:Show()
  else
    k.parch:Hide()
    k.fill:Show(); k.fill:Layout(r); k.fill:Color(S.bg)
  end
  if S.frame then
    k.line:Hide(); k.frame:Color(S.frame); k.frame:Show()
  else
    k.frame:Hide(); k.line:Show(); k.line:Layout(r); k.line:Color(S.edge)
  end
  -- header: Night = coloured rounded strip with a gold line; Classic = gold divider with a diamond; Glass = nothing
  local hd = f.head
  if S.head then
    hd.fill:Show(); hd.fill:Layout(r, 1, 28); hd.fill:Color(S.head)
  else
    hd.fill:Hide()
  end
  hd.line:ClearAllPoints()
  if S.headLine then
    hd.line:SetColorTexture(S.headLine[1], S.headLine[2], S.headLine[3], S.headLine[4] or 1)
    hd.line:SetPoint("BOTTOMLEFT", 12, 0); hd.line:SetPoint("BOTTOMRIGHT", -12, 0); hd.line:Show(); hd.diamond:Hide()
  elseif S.divider then
    hd.line:SetColorTexture(S.divider[1], S.divider[2], S.divider[3], 1)
    hd.line:SetPoint("BOTTOMLEFT", 12, 0); hd.line:SetPoint("BOTTOMRIGHT", -12, 0); hd.line:Show()
    hd.diamond:SetVertexColor(S.frame[1], S.frame[2], S.frame[3], 1); hd.diamond:Show()
  else
    hd.line:Hide(); hd.diamond:Hide()
  end
  hd.icon:SetShown(S.head ~= nil)
  f.title:ClearAllPoints()
  f.title:SetPoint("LEFT", S.head and 26 or 12, 0)
  Sk.Font(f.title, S.titleSize or 12, S.titleFont and "" or "", true)
  local tc = S.title
  f.title:SetTextColor(tc[1], tc[2], tc[3], tc[4] or 1)
  if f.title.SetShadowColor then f.title:SetShadowColor(0, 0, 0, S.titleFont and 1 or 0.6); f.title:SetShadowOffset(1, -1) end
  UI.Refresh()
end

function UI.Show() UI.Create(); f:Show(); if SousouPathDB then SousouPathDB.shown = true end; lastGoalKey = nil; UI.Refresh() end
function UI.Hide() if f then f:Hide() end; if SousouPathDB then SousouPathDB.shown = false end; OFA.Arrow.SetGoal(nil); if OFA.UseItem then OFA.UseItem.Apply() end end
function UI.Toggle()
  UI.Create()
  if f:IsShown() then UI.Hide() else UI.Show() end
end

-- quests in your log that the route does not use and that are grey for your level: safe to abandon
function UI.OldQuests(ctx, plan)
  local used = {}
  for _, s in ipairs((plan and plan.steps) or {}) do
    if s.q then used[s.q] = true end
    for _, d in ipairs(s.quests or {}) do used[d] = true end
  end
  local out = {}
  for id in pairs(ctx.active or {}) do
    local q = OFA.Data.quests[id]
    if q and not used[id] and not q.classQ and ctx.level - (q.lvl or ctx.level) > OFA.Router.GreenRange(ctx.level) then
      out[#out + 1] = q
    end
  end
  table.sort(out, function(a, b) return (a.lvl or 0) < (b.lvl or 0) end)
  return out
end

-- for tests: texts of the visible rows
-- test helper: heights of the visible rows that show an icon circle
function UI.CircleRowHeights()
  local out = {}
  for i = 1, used do
    local r = rows[i]
    if r and r.shown ~= false and r.iconBg:IsShown() then out[#out + 1] = r:GetHeight() end
  end
  return out
end

function UI.VisibleText()
  local out = {}
  for i = 1, used do
    local r = rows[i]
    if r and r.shown ~= false then
      local cnt = r.count:GetText()
      out[#out + 1] = (r.left:GetText() or "") .. ((cnt and cnt ~= "") and ("  " .. cnt) or "") ..
        ((r.right:GetText() and r.right:GetText() ~= "") and (" [" .. r.right:GetText() .. "]") or "")
    end
  end
  return table.concat(out, " | ")
end
