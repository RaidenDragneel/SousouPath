local ADDON, OFA = ...
local Tr = OFA.T
local W = {}
OFA.Window = W
OFA.Settings = { Toggle = function() W.Toggle("options") end }   -- compatibility

local GOLD = { 0.90, 0.73, 0.40 }
local GOLDHEX, DIMHEX, WHITEHEX, OFF = "|cffd9ad40", "|cff9d9d9d", "|cffffffff", "|r"
local WIN_W, WIN_H = 800, 540
local NROWS, ROWH = 11, 30
local TABS = {
  { key = "route", label = "Route" },
  { key = "completed", label = "Completed" },
  { key = "zones", label = "Zones" },
  { key = "dungeons", label = "Dungeon" },
  { key = "options", label = "Options" },
}

local win, header, panels, tabButtons, current = nil, nil, {}, {}, "route"

---------------------------------------------------------------- graphic helpers
local function solid(parent, layer, c)
  local t = parent:CreateTexture(nil, layer or "BACKGROUND")
  t:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
  return t
end

local function frameBorder(f, c)
  local function edge(p1, p2, w, h)
    local t = solid(f, "BORDER", c)
    t:SetPoint(p1)
    t:SetPoint(p2)
    if w then t:SetWidth(w) end
    if h then t:SetHeight(h) end
  end
  edge("TOPLEFT", "TOPRIGHT", nil, 1)
  edge("BOTTOMLEFT", "BOTTOMRIGHT", nil, 1)
  edge("TOPLEFT", "BOTTOMLEFT", 1, nil)
  edge("TOPRIGHT", "BOTTOMRIGHT", 1, nil)
end

local function text(parent, size, x, y, w, justify, color)
  local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  if STANDARD_TEXT_FONT then fs:SetFont(STANDARD_TEXT_FONT, size, "") end
  fs:SetPoint("TOPLEFT", x, y)
  if w then fs:SetWidth(w) end
  fs:SetJustifyH(justify or "LEFT")
  fs:SetWordWrap(false)
  if color then fs:SetTextColor(color[1], color[2], color[3]) end
  return fs
end

-- horizontal gradient compatible with both SetGradient signatures
local function gradient(tex, l, r)
  tex:SetColorTexture(1, 1, 1, 1)
  local ok = false
  if CreateColor and tex.SetGradient then
    ok = pcall(tex.SetGradient, tex, "HORIZONTAL", CreateColor(l[1], l[2], l[3], l[4]), CreateColor(r[1], r[2], r[3], r[4]))
  end
  if not ok and tex.SetGradientAlpha then
    ok = pcall(tex.SetGradientAlpha, tex, "HORIZONTAL", l[1], l[2], l[3], l[4], r[1], r[2], r[3], r[4])
  end
  if not ok then tex:SetColorTexture(l[1], l[2], l[3], l[4]) end
end

local function circle(tex, parent)
  return pcall(function()
    local m = parent:CreateMaskTexture()
    m:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    m:SetAllPoints(tex)
    tex:AddMaskTexture(m)
  end)
end

local function button(parent, label, w, h, onClick)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(w, h or 22)
  b.bg = solid(b, "BACKGROUND", { 0.133, 0.145, 0.204, 1 })
  b.bg:SetAllPoints()
  frameBorder(b, { 0.24, 0.26, 0.36, 1 })
  b.label = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  b.label:SetPoint("CENTER")
  -- a longer translation never spills out of the button: it is cut with "..."
  b.label:SetWidth(w - 8)
  if b.label.SetWordWrap then b.label:SetWordWrap(false) end
  b.label:SetText(label)
  b:SetScript("OnEnter", function(self) self.bg:SetColorTexture(0.20, 0.22, 0.31, 1) end)
  b:SetScript("OnLeave", function(self) self.bg:SetColorTexture(0.133, 0.145, 0.204, 1) end)
  b:SetScript("OnClick", onClick)
  return b
end

-- box style selector: rounded segmented control (A Night, B Classic WoW, C Minimal glass), the chosen one in gold
local function styleSelector(parent, x, y, bw)
  local Sk = OFA.Skin
  local sel = { buttons = {} }
  bw = bw or 120
  local lbl = text(parent, 10, x, y, 300, "LEFT", GOLD)
  lbl:SetText(Tr("BOX STYLE"))
  local n = #Sk.ORDER
  local holder = CreateFrame("Frame", nil, parent)
  holder:SetPoint("TOPLEFT", x, y - 16)
  holder:SetSize(n * bw + 8, 30)
  sel.bg = Sk.Round(holder, "BACKGROUND", 0)
  sel.bg:Layout(9, 0)
  sel.bg:Color({ 0.095, 0.115, 0.185, 0.95 })
  for i, key in ipairs(Sk.ORDER) do
    local sk = Sk.LIST[key]
    local b = CreateFrame("Button", nil, holder)
    b:SetSize(bw, 22)
    b:SetPoint("TOPLEFT", 4 + (i - 1) * bw, -4)
    b.card = Sk.Round(b, "ARTWORK", 0)
    b.card:Layout(7, 0)
    b.label = text(b, 11, 0, -5, bw, "CENTER")
    b.label:SetText(key .. "  " .. Tr(sk.name))
    b.key = key
    b:SetScript("OnClick", function() Sk.Set(key); sel.refresh() end)
    b:SetScript("OnEnter", function(self)
      self.hover = true; sel.refresh()
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:AddLine(Tr(sk.name), 1, 1, 1)
      GameTooltip:AddLine(Tr(sk.desc), 0.8, 0.8, 0.8, true)
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function(self) self.hover = false; sel.refresh(); GameTooltip:Hide() end)
    sel.buttons[i] = b
  end
  function sel.refresh()
    local cur = Sk.Key()
    for _, b in ipairs(sel.buttons) do
      if b.key == cur then
        b.card:Show(); b.card:Color({ GOLD[1], GOLD[2], GOLD[3], 1 })
        b.label:SetTextColor(0.07, 0.09, 0.15)
      elseif b.hover then
        b.card:Show(); b.card:Color({ 0.17, 0.20, 0.30, 1 })
        b.label:SetTextColor(1, 1, 1)
      else
        b.card:Hide()
        b.label:SetTextColor(0.78, 0.81, 0.88)
      end
    end
  end
  sel.refresh()
  return sel
end

-- switch: rounded track with a sliding knob (gold when on). sw:Set(on, animate)
local SW_W, SW_H, KNOB = 34, 18, 14
local function switch(parent)
  local Sk = OFA.Skin
  local sw = CreateFrame("Frame", nil, parent)
  sw:SetSize(SW_W, SW_H)
  sw.track = Sk.Pill(sw, "ARTWORK")
  sw.track:Place(sw, "TOPLEFT", 0, 0, SW_W, SW_H)
  sw.glow = sw:CreateTexture(nil, "BORDER")
  sw.glow:SetTexture(Sk.M("shadow"))
  sw.glow:SetPoint("TOPLEFT", -10, 10)
  sw.glow:SetPoint("BOTTOMRIGHT", 10, -10)
  sw.knob = sw:CreateTexture(nil, "OVERLAY")
  sw.knob:SetTexture(Sk.M("disc"))
  sw.knob:SetSize(KNOB, KNOB)
  sw.pos, sw.target = 0, 0
  local function paint()
    local t = sw.pos
    -- track: off = slate, on = gold (blended while sliding)
    local off, on = { 0.20, 0.23, 0.32 }, { GOLD[1], GOLD[2], GOLD[3] }
    local c = { off[1] + (on[1] - off[1]) * t, off[2] + (on[2] - off[2]) * t, off[3] + (on[3] - off[3]) * t, 1 }
    sw.track:Color(c)
    sw.glow:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], 0.35 * t)
    local kc = t > 0.5 and { 0.07, 0.09, 0.15 } or { 0.66, 0.70, 0.80 }
    sw.knob:SetVertexColor(kc[1], kc[2], kc[3], 1)
    sw.knob:ClearAllPoints()
    sw.knob:SetPoint("LEFT", sw, "LEFT", 2 + (SW_W - KNOB - 4) * t, 0)
  end
  function sw:Set(on, animate)
    sw.target = on and 1 or 0
    if not animate then
      sw.pos = sw.target
      sw:SetScript("OnUpdate", nil)
      paint()
      return
    end
    sw:SetScript("OnUpdate", function(self, el)
      local step = (el or 0.016) / 0.12                       -- ~0.12 s to slide
      if self.pos < self.target then self.pos = math.min(self.target, self.pos + step)
      else self.pos = math.max(self.target, self.pos - step) end
      paint()
      if self.pos == self.target then self:SetScript("OnUpdate", nil) end
    end)
  end
  paint()
  return sw
end

-- option row: a rounded card with the label, a short description and the switch on the right
local function toggleRow(parent, y, label, desc, get, set, h, w)
  local Sk = OFA.Skin
  local r = CreateFrame("Button", nil, parent)
  r:SetSize(w or 560, h or 42)
  r:SetPoint("TOPLEFT", 0, y)
  r.card = Sk.Round(r, "BACKGROUND", 0)
  r.card:Layout(7, 2)
  local CARD, HOVER = { 0.095, 0.115, 0.185, 0.9 }, { 0.13, 0.155, 0.24, 0.95 }
  r.card:Color(CARD)
  r.sw = switch(r)
  r.sw:SetPoint("RIGHT", -12, 0)
  local hasDesc = desc and desc ~= ""
  r.label = text(r, 12, 14, hasDesc and -7 or -((h or 42) - 12) / 2, (w or 560) - 70)
  r.label:SetText(label)
  r.desc = text(r, 10, 14, -23, (w or 560) - 70, "LEFT", { 0.58, 0.63, 0.73 })
  r.desc:SetText(desc or "")
  r.refresh = function(animate)
    local on = get() and true or false
    r.sw:Set(on, animate)
    r.label:SetTextColor(on and 1 or 0.82, on and 1 or 0.84, on and 1 or 0.9)
  end
  r:SetScript("OnEnter", function() r.card:Color(HOVER) end)
  r:SetScript("OnLeave", function() r.card:Color(CARD) end)
  r:SetScript("OnClick", function() set(not get()); r.refresh(true) end)
  pcall(r.refresh)          -- the value may not be ready yet (wizard): panels refresh again when shown
  return r
end


local function newPanel()
  local p = CreateFrame("Frame", nil, win)
  p:SetSize(776, 372)
  p:SetPoint("TOPLEFT", 12, -136)
  p.side = CreateFrame("Frame", nil, p)
  p.side:SetSize(188, 372)
  p.side:SetPoint("TOPLEFT", 0, 0)
  p.content = CreateFrame("Frame", nil, p)
  p.content:SetSize(574, 372)
  p.content:SetPoint("TOPLEFT", 202, 0)
  local div = solid(p, "ARTWORK", { 0.24, 0.26, 0.36, 0.55 })
  div:SetPoint("TOPLEFT", 195, 0)
  div:SetPoint("BOTTOMLEFT", 195, 0)
  div:SetWidth(1)
  p:Hide()
  return p
end

---------------------------------------------------------------- quest tables (Route, Completed)
local ST_COLOR = {
  todo = { 1.00, 0.82, 0.00 }, doing = { 0.40, 0.80, 1.00 }, ready = { 0.30, 0.90, 0.40 }, done = { 0.55, 0.55, 0.55 },
}

local function zoneNameOf(z)
  local Z = OFA.Zones[z]
  return Z and Z.name or "?"
end

-- layout: columns {x, width}
local ROUTE_LAYOUT = {
  heads = { { "STATUS", 10 }, { "QUEST", 98 }, { "QUEST GIVER", 304 }, { "LVL", 440 } },
  status = { 10, 84 }, quest = { 98, 200 }, npc = { 304, 130 }, lvl = { 440, 40 }, btn = true,
}
local DONE_LAYOUT = {
  heads = { { "QUEST", 10 }, { "QUEST GIVER", 256 }, { "LVL", 402 }, { "ZONE", 466 } },
  quest = { 10, 236 }, npc = { 256, 140 }, lvl = { 402, 56 }, zone = { 466, 58 },
}

local STOPS_LAYOUT = {
  heads = { { "ACTION", 30 }, { "QUEST", 116 }, { "DETAILS", 372 } },
  status = { 30, 80 }, quest = { 116, 250 }, npc = { 372, 150 }, lvl = { 528, 20 }, btn = true,
}
local VERB = {
  pickup = { "Pick up", ST_COLOR.todo }, objective = { "Do", ST_COLOR.doing },
  turnin = { "Turn in", ST_COLOR.ready }, dungeon = { "Dungeon", { 1.00, 0.50, 0.25 } },
  bind = { "Inn", { 0.55, 0.80, 1.00 } }, hearth = { "Hearth", { 0.55, 0.80, 1.00 } },
  abandon = { "Abandon", { 0.60, 0.60, 0.60 } }, flight = { "Flight", { 0.55, 0.80, 1.00 } },
  grind = { "Grind", { 0.95, 0.45, 0.40 } }, train = { "Trainer", { 0.55, 0.80, 1.00 } }, vendor = { "Merchant", { 0.55, 0.80, 1.00 } },
}

local function makeTable(p, layout)
  local cont = p.content
  for _, c in ipairs(layout.heads) do text(cont, 9, c[2], -4, 150, "LEFT", GOLD):SetText(Tr(c[1])) end
  local line = solid(cont, "ARTWORK", { 0.24, 0.26, 0.36, 0.55 })
  line:SetPoint("TOPLEFT", 0, -20)
  line:SetPoint("TOPRIGHT", -10, -20)
  line:SetHeight(1)

  p.rows = {}
  for r = 1, NROWS do
    local row = CreateFrame("Button", nil, cont)
    row:SetSize(560, ROWH)
    row:SetPoint("TOPLEFT", 0, -22 - (r - 1) * ROWH)
    row.bg = solid(row, "BACKGROUND", { 1, 1, 1, 0 })
    row.bg:SetAllPoints()
    row.accent = solid(row, "ARTWORK", GOLD)
    row.accent:SetPoint("TOPLEFT", 0, -3)
    row.accent:SetPoint("BOTTOMLEFT", 0, 3)
    row.accent:SetWidth(3)
    row.head = text(row, 11, 10, -9, 540, "LEFT", GOLD)
    if layout.status then row.status = text(row, 11, layout.status[1], -9, layout.status[2]) end
    row.quest = text(row, 12, layout.quest[1], -4, layout.quest[2])
    row.sub = text(row, 9, layout.quest[1], -18, layout.quest[2], "LEFT", { 0.6, 0.6, 0.6 })
    row.npc = text(row, 11, layout.npc[1], -9, layout.npc[2])
    row.lvl = text(row, 11, layout.lvl[1], -9, layout.lvl[2])
    if layout.zone then row.zone = text(row, 10, layout.zone[1], -9, layout.zone[2], "LEFT", { 0.75, 0.75, 0.75 }) end
    if layout.btn then
      row.btn = button(row, Tr("Go"), 36, 20, function(self)
        if type(self.step) == "table" then OFA.Arrow.PointTo(self.step) end
      end)
      row.btn:SetPoint("TOPRIGHT", -12, -5)
      local base = row.btn:GetScript("OnEnter")
      row.btn:SetScript("OnEnter", function(self)
        if base then base(self) end
        if type(self.step) == "table" then
          GameTooltip:SetOwner(self, "ANCHOR_LEFT")
          GameTooltip:AddLine(Tr("Mark on the map"), GOLD[1], GOLD[2], GOLD[3])
          GameTooltip:AddLine(string.format("%s  %.1f, %.1f", zoneNameOf(self.step.z), self.step.x, self.step.y), 1, 1, 1)
          GameTooltip:Show()
        end
      end)
      local baseLeave = row.btn:GetScript("OnLeave")
      row.btn:SetScript("OnLeave", function(self)
        if baseLeave then baseLeave(self) end
        GameTooltip:Hide()
      end)
    end
    -- note on the quest (UI/Notes.lua): bright when there is one, yours framed in gold
    row.note = CreateFrame("Button", nil, row)
    row.note:SetSize(20, 20)
    row.note.icon = row.note:CreateTexture(nil, "ARTWORK")
    row.note.icon:SetPoint("TOPLEFT", 2, -2)
    row.note.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    row.note.icon:SetTexture("Interface\\Icons\\INV_Misc_Note_01")
    row.note.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.note.bg = solid(row.note, "BACKGROUND", { 0.133, 0.145, 0.204, 1 })
    row.note.bg:SetAllPoints()
    row.note.edge = {}
    for i, pp in ipairs({ { "TOPLEFT", "TOPRIGHT", nil, 1 }, { "BOTTOMLEFT", "BOTTOMRIGHT", nil, 1 },
      { "TOPLEFT", "BOTTOMLEFT", 1, nil }, { "TOPRIGHT", "BOTTOMRIGHT", 1, nil } }) do
      local t = solid(row.note, "BORDER", GOLD)
      t:SetPoint(pp[1]); t:SetPoint(pp[2])
      if pp[3] then t:SetWidth(pp[3]) end
      if pp[4] then t:SetHeight(pp[4]) end
      row.note.edge[i] = t
    end
    row.note:SetScript("OnClick", function(self) if row.q then OFA.Notes.Open(row.q) end end)
    row.note:SetScript("OnEnter", function(self)
      self.bg:SetColorTexture(0.20, 0.22, 0.31, 1)
      if not row.q then return end
      GameTooltip:SetOwner(self, "ANCHOR_LEFT")
      GameTooltip:AddLine(Tr("Notes"), GOLD[1], GOLD[2], GOLD[3])
      local lines = OFA.Notes.TooltipLines(row.q.id)
      for _, l in ipairs(lines) do GameTooltip:AddLine(l[1], l[2][1], l[2][2], l[2][3], true) end
      GameTooltip:AddLine(Tr("Click: write a note for this quest"), 0.6, 0.6, 0.6)
      GameTooltip:Show()
    end)
    row.note:SetScript("OnLeave", function(self) self.bg:SetColorTexture(0.133, 0.145, 0.204, 1); GameTooltip:Hide() end)
    row.note:Hide()
    row:SetScript("OnEnter", function(self)
      if self.q then OFA.HintTip.Show(self, self.q, self.state, "ANCHOR_RIGHT") end
    end)
    row:SetScript("OnLeave", function() OFA.HintTip.Hide() end)
    -- level groups of the route: a click opens / closes them
    row:SetScript("OnClick", function(self) if self.item and self.item.toggle then self.item.toggle() end end)
    p.rows[r] = row
  end

  p.track = solid(cont, "ARTWORK", { 1, 1, 1, 0.06 })
  p.track:SetSize(4, NROWS * ROWH)
  p.track:SetPoint("TOPRIGHT", -2, -22)
  p.thumb = solid(cont, "OVERLAY", { GOLD[1], GOLD[2], GOLD[3], 0.7 })
  p.thumb:SetSize(4, 40)
  p.thumb:SetPoint("TOPRIGHT", -2, -22)
  p.hint = text(cont, 9, 10, -358, 500, "LEFT", { 0.5, 0.5, 0.5 })
  p.offset = 0
  p:EnableMouseWheel(true)
  p:SetScript("OnMouseWheel", function(self, delta)
    self.offset = math.max(0, math.min(self.maxOffset or 0, self.offset - delta * 2))
    W.Refresh()
  end)
end

-- the note button of a quest row: next to the Go button when there is one
local function showNote(row, q)
  local b = row.note
  if not (q and q.id and OFA.Notes) then b:Hide(); return end
  local mine, others = OFA.Community.Notes(q.id)
  b:ClearAllPoints()
  if row.btn and row.btn:IsShown() then b:SetPoint("RIGHT", row.btn, "LEFT", -6, 0) else b:SetPoint("TOPRIGHT", -12, -5) end
  local any = mine or #others > 0
  if b.icon.SetDesaturated then b.icon:SetDesaturated(not any) end
  b.icon:SetAlpha(any and 1 or 0.35)
  for _, t in ipairs(b.edge) do
    if mine then t:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1) else t:SetColorTexture(0.24, 0.26, 0.36, 1) end
  end
  b:Show()
end

local function fillRow(row, item, ctx, done)
  if item.head then
    row.q = nil
    row.head:SetText(item.text)
    row.quest:SetText(""); row.sub:SetText(""); row.npc:SetText(""); row.lvl:SetText("")
    if row.status then row.status:SetText("") end
    if row.zone then row.zone:SetText("") end
    row.accent:Hide()
    if row.btn then row.btn:Hide(); row.btn.step = nil end
    row.note:Hide()
    row.bg:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.10)
    return
  end
  local r = item.row
  row.q, row.state = r.q, r.state
  local c = ST_COLOR[r.state] or ST_COLOR.todo
  row.head:SetText("")
  row.accent:SetColorTexture(c[1], c[2], c[3], 1)
  row.accent:Show()
  if row.status then
    row.status:SetText(OFA.QuestList.LABEL[r.state] or "")
    row.status:SetTextColor(c[1], c[2], c[3])
  end
  row.quest:SetText(r.name)
  row.sub:SetText(r.sub or "")
  row.npc:SetText(r.npc and (GOLDHEX .. r.npc .. OFF) or "")
  row.lvl:SetText(r.tag)
  -- difficulty colors like Blizzard (grey / green / yellow / orange / red)
  local ql = (r.lvl and r.lvl > 0) and r.lvl or ctx.level
  local dr, dg, db = OFA.Pins.DiffColor(ql, ctx.level, ctx.greenRange)
  row.quest:SetTextColor(dr, dg, db)
  row.lvl:SetTextColor(dr, dg, db)
  if row.zone then row.zone:SetText(r.zone and zoneNameOf(r.zone) or "") end
  if row.btn then
    if r.target then row.btn:Show(); row.btn.step = r.target else row.btn:Hide(); row.btn.step = nil end
  end
  showNote(row, r.q)
  if item.first then
    row.bg:SetColorTexture(c[1], c[2], c[3], 0.12)
  else
    row.bg:SetColorTexture(1, 1, 1, item.alt and 0.035 or 0)
  end
end

local function fillStopRow(row, item, ctx)
  if item.stop then
    local st = item.stop
    row.q = nil
    row.head:SetText(string.format("%s%d%s    %s%s%s    %s%s  %.0f, %.0f%s", GOLDHEX, st.n, OFF, WHITEHEX, st.title, OFF,
      DIMHEX, zoneNameOf(st.z), st.x, st.y, OFF))
    row.status:SetText(""); row.quest:SetText(""); row.sub:SetText(""); row.npc:SetText(""); row.lvl:SetText("")
    row.accent:Hide()
    row.btn:Show()
    row.btn.step = { z = st.z, x = st.x, y = st.y }
    row.note:Hide()
    row.bg:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], item.first and 0.20 or 0.10)
    return
  end
  local s = item.step
  local q = s.q and OFA.Data.quests[s.q]
  local act = s.q and ctx.active[s.q]
  local state = act and (act.complete and "ready" or "doing") or "todo"
  local v = VERB[s.kind] or VERB.pickup
  if s.kind == "objective" then v = { OFA.QuestList.ObjectiveVerb(q), v[2] } end
  row.head:SetText("")
  row.q, row.state = q, state
  row.accent:SetColorTexture(v[2][1], v[2][2], v[2][3], 1)
  row.accent:Show()
  row.status:SetText(Tr(v[1]))
  row.status:SetTextColor(v[2][1], v[2][2], v[2][3])
  row.btn:Hide()
  row.btn.step = nil
  row.lvl:SetText("")
  if q then
    local ql = OFA.Pins.Level(q, ctx)
    local dr, dg, db = OFA.Pins.DiffColor(ql, ctx.level, ctx.greenRange)
    row.quest:SetText(OFA.Pins.Tag(q, ctx.level, ql) .. " " .. q.name)
    row.quest:SetTextColor(dr, dg, db)
  else
    row.quest:SetText(tostring(s.name))
    row.quest:SetTextColor(1, 0.5, 0.25)
  end
  local detail, sub = "", ""
  if s.kind == "pickup" then
    detail = s.who and (GOLDHEX .. s.who .. OFF) or ""
    sub = s.turn and (Tr("Turn in to: ") .. s.turn) or ""
    if q and q.s and q.s.drop then sub = Tr("Starts with \"") .. q.s.drop .. "\" (" .. (q.s.dk == "obj" and Tr("open it") or Tr("kill it")) .. ")" end
  elseif s.kind == "objective" then
    local objs = act and act.objectives
    if objs and objs[1] then
      local t, cnt = OFA.UI.ObjectiveLine(objs[1])
      detail = (cnt ~= "" and (cnt .. "  ") or "") .. t
    else
      detail = s.what or ""
    end
    sub = s.turn and (Tr("Turn in to: ") .. s.turn) or ""
  elseif s.kind == "turnin" then
    detail = s.who and (GOLDHEX .. s.who .. OFF) or ""
  elseif s.kind == "dungeon" then
    detail = string.format(Tr("%d quests, group"), #(s.quests or {}))
  elseif s.kind == "bind" then
    detail = s.inn and (GOLDHEX .. s.inn .. OFF) or ""
    sub = Tr("you will come back here: the stone saves the trip")
  elseif s.kind == "hearth" then
    detail = s.inn and (Tr("back to ") .. GOLDHEX .. s.inn .. OFF) or ""
  elseif s.kind == "abandon" then
    detail = Tr("log full: no longer worth it")
  elseif s.kind == "flight" then
    detail = s.who and (GOLDHEX .. s.who .. OFF) or ""
    sub = Tr("the route flies from here later")
  elseif s.kind == "grind" then
    detail = s.who and (GOLDHEX .. s.who .. OFF) or ""
    sub = s.name
  elseif s.kind == "train" then
    detail = s.who and (GOLDHEX .. s.who .. OFF) or ""
    sub = Tr("new spells are waiting")
  elseif s.kind == "vendor" then
    detail = s.who and (GOLDHEX .. s.who .. OFF) or ""
    sub = Tr("food, water and ammo")
  end
  row.npc:SetText(detail)
  row.sub:SetText(sub)
  showNote(row, q)
  row.bg:SetColorTexture(1, 1, 1, item.alt and 0.035 or 0)
end

local function renderTable(p, list, ctx, filler)
  filler = filler or fillRow
  p.maxOffset = math.max(0, #list - NROWS)
  p.offset = math.max(0, math.min(p.offset, p.maxOffset))
  for r = 1, NROWS do
    local item = list[p.offset + r]
    local row = p.rows[r]
    if item then
      row:Show()
      row.item = item
      filler(row, item, ctx)
    else
      row:Hide()
    end
  end
  local frac = (#list > 0) and math.min(1, NROWS / #list) or 1
  p.thumb:SetHeight(math.max(18, NROWS * ROWH * frac))
  local travel = NROWS * ROWH - (NROWS * ROWH * frac)
  local pos = p.maxOffset > 0 and (p.offset / p.maxOffset) or 0
  p.thumb:ClearAllPoints()
  p.thumb:SetPoint("TOPRIGHT", -2, -22 - travel * pos)
end

---------------------------------------------------------------- tab: route
local function setView(p, view)
  SousouPathDB.view = view
  W.Refresh()
end

local function buildRoute(p)
  local side = p.side
  text(side, 10, 4, -2, 180, "LEFT", GOLD):SetText(Tr("ROUTE"))
  -- toggle: dungeon quests in the route
  local d = toggleRow(side, -16, Tr("Dungeon quests"), Tr("in the route (group needed)"),
    function() return SousouPathDB.dungeons ~= false end,
    function(v) SousouPathDB.dungeons = v; OFA.Recompute() end, 40, 186)
  p.dungToggle = d

  -- view: itinerary by stops or list by zone (like the quest log)
  text(side, 10, 4, -62, 180, "LEFT", GOLD):SetText("VIEW")
  p.viewBtns = {}
  local vb1 = CreateFrame("Button", nil, side)
  local vb2 = CreateFrame("Button", nil, side)
  for i, spec in ipairs({ { vb1, Tr("Stops (itinerary)"), "stops" }, { vb2, Tr("By zone (quest log)"), "zones" } }) do
    local b, label, key = spec[1], spec[2], spec[3]
    b:SetSize(182, 22)
    b:SetPoint("TOPLEFT", 0, -78 - (i - 1) * 24)
    b.bg = solid(b, "BACKGROUND", { GOLD[1], GOLD[2], GOLD[3], 0 })
    b.bg:SetAllPoints()
    b.fs = text(b, 12, 8, -5, 166)
    b.fs:SetText(label)
    b.key = key
    b:SetScript("OnClick", function() setView(p, key) end)
    p.viewBtns[i] = b
  end

  text(side, 10, 4, -134, 180, "LEFT", GOLD):SetText("SUMMARY")
  p.sum = {}
  OFA.Window.SumText = function() return p.sum[2] and p.sum[2]:GetText() or "" end
  for i = 1, 3 do p.sum[i] = text(side, 11, 4, -152 - (i - 1) * 16, 180) end

  text(side, 10, 4, -208, 180, "LEFT", GOLD):SetText(Tr("QUEST STATES"))
  p.states = {}
  for i, k in ipairs({ "todo", "doing", "ready" }) do
    local sw = solid(side, "ARTWORK", ST_COLOR[k])
    sw:SetSize(9, 9)
    sw:SetPoint("TOPLEFT", 6, -230 - (i - 1) * 20)
    local lab = text(side, 11, 22, -227 - (i - 1) * 20, 110)
    lab:SetText(OFA.QuestList.LABEL[k])
    lab:SetTextColor(ST_COLOR[k][1], ST_COLOR[k][2], ST_COLOR[k][3])
    p.states[k] = text(side, 11, 134, -227 - (i - 1) * 20, 50, "RIGHT")
  end
  p.doneLine = text(side, 10, 4, -296, 184, "LEFT", { 0.6, 0.6, 0.6 })
  p.doneLine:SetText(Tr("Shift on a quest: where to go"))
  -- the route is fixed once built: this rebuilds it from where you are now
  p.recalc = button(side, Tr("Recalculate route"), 182, 22, function()
    OFA.Route.Rebuild(Tr("asked by you"))
    OFA.Recompute()
  end)
  p.recalc:SetPoint("TOPLEFT", 0, -318)
  -- while the route is rebuilt the button is a progress bar (it takes a few seconds)
  p.recalc.fill = solid(p.recalc, "ARTWORK", { GOLD[1], GOLD[2], GOLD[3], 0.35 })
  p.recalc.fill:SetPoint("TOPLEFT", 1, -1)
  p.recalc.fill:SetPoint("BOTTOMLEFT", 1, 1)
  p.recalc.fill:SetWidth(1)
  p.recalc.fill:Hide()
  W.recalc = p.recalc

  -- the two views are separate frames inside the content
  p.v1 = CreateFrame("Frame", nil, p.content)
  p.v1:SetAllPoints(p.content)
  p.v1.content = p.v1
  makeTable(p.v1, STOPS_LAYOUT)
  p.v2 = CreateFrame("Frame", nil, p.content)
  p.v2:SetAllPoints(p.content)
  p.v2.content = p.v2
  makeTable(p.v2, ROUTE_LAYOUT)
end

local function refreshRoute(p)
  local plan, ctx = OFA.plan, OFA.ctx
  if not (plan and ctx) then return end
  -- the window shows the WHOLE route still to do (the box and the pins only need the next steps)
  if plan.fromRoute then plan = OFA.Route.View(ctx, nil, 100000) or plan end
  local view = SousouPathDB.view == "zones" and "zones" or "stops"
  for _, b in ipairs(p.viewBtns) do
    local on = b.key == view
    b.bg:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], on and 0.18 or 0)
    if on then b.fs:SetTextColor(1, 0.85, 0.4) else b.fs:SetTextColor(0.75, 0.75, 0.75) end
  end
  if view == "stops" then p.v1:Show(); p.v2:Hide() else p.v2:Show(); p.v1:Hide() end
  p.dungToggle.refresh()

  local rows, extra = OFA.QuestList.Build(ctx, plan)
  local counts = OFA.QuestList.Counts(rows, extra)
  for k, fs in pairs(p.states) do fs:SetText(tostring(counts[k] or 0)) end
  if plan.capped then
    p.sum[1]:SetText(Tr("Max level")); p.sum[2]:SetText(""); p.sum[3]:SetText("")
    for _, fs in pairs(p.states) do fs:SetText("0") end
    renderTable(p.v1, { { head = true, text = OFA.L.capped } }, ctx, fillRow)
    renderTable(p.v2, { { head = true, text = OFA.L.capped } }, ctx, fillRow)
    return
  end
  W.ShowProgress()
  if OFA.Route.building then
    p.sum[1]:SetText(GOLDHEX .. Tr("Recalculating your route...") .. OFF)
    p.sum[2]:SetText("")
  elseif plan.fromRoute then
    p.sum[1]:SetText(string.format(Tr("Level %d  >  %d"), ctx.level, plan.routeTo or plan.endLevel))
    -- the time until the route's last level: the same rule as the box (your real pace once measured, otherwise the
    -- route's estimate, as the wizard); else to the end of the route
    local secs = OFA.Guide.TimeToLevel(plan, ctx, plan.routeTo or 0) or plan.routeLeft or 0
    -- written like the box ("3h 30m"), so the two read the same
    local hm = secs >= 3600 and string.format(Tr("%dh %02dm"), math.floor(secs / 3600), math.floor(secs / 60) % 60)
      or string.format("%dm", math.max(1, math.floor(secs / 60)))
    p.sum[2]:SetText(string.format(Tr("%s to go"), hm))
  else
    p.sum[1]:SetText(string.format(Tr("Level %d  >  %d"), ctx.level, plan.endLevel))
    p.sum[2]:SetText(string.format(Tr("~%d min estimated"), math.floor(plan.seconds / 60 + 0.5)))
  end
  local addedNames = {}
  for _, z in ipairs(plan.added or {}) do if OFA.Zones[z] and #addedNames < 2 then addedNames[#addedNames + 1] = OFA.Zones[z].name end end
  if #addedNames > 0 then
    p.sum[3]:SetText(GOLDHEX .. "+ " .. table.concat(addedNames, ", ") .. ((#plan.added > 2) and string.format(" +%d", #plan.added - 2) or "") .. OFF)
  elseif plan.fromRoute and not OFA.Route.building and (plan.routeTo or 60) < (OFA.MAX_LEVEL or 60) then
    -- your zones run out before the last level (and the automatic widening is off): say so, and what to do
    p.sum[3]:SetText("|cffff7060" .. Tr("Your zones end here: add zones") .. OFF)
  else
    p.sum[3]:SetText(ctx.unknown and ctx.unknown > 0 and (DIMHEX .. ctx.unknown .. Tr(" log quests not in DB") .. OFF) or "")
  end

  if view == "stops" then
    -- itinerary: numbered stops (place) with what to do there, grouped by level in an accordion
    -- (the level you are at is open, the others closed: the whole route to 60 is long)
    local stops = OFA.QuestList.Stops(ctx, plan)
    local groups, byL = {}, {}
    for i, st in ipairs(stops) do
      local L = (st.items[1] and st.items[1].lvl) or ctx.level
      local g = byL[L]
      if not g then g = { level = L, stops = {}, zones = {}, zlist = {} }; byL[L] = g; groups[#groups + 1] = g end
      g.stops[#g.stops + 1] = { st = st, n = i }
      if st.z and not g.zones[st.z] and OFA.Zones[st.z] and not OFA.Zones[st.z].hub then
        g.zones[st.z] = true; g.zlist[#g.zlist + 1] = OFA.Zones[st.z].name
      end
    end
    p.open = p.open or {}
    local current = groups[1] and groups[1].level
    local list = {}
    for _, g in ipairs(groups) do
      local open = p.open[g.level]
      if open == nil then open = (g.level == current) end
      local zn = table.concat(g.zlist, ", ", 1, math.min(2, #g.zlist)) .. (#g.zlist > 2 and string.format(" +%d", #g.zlist - 2) or "")
      list[#list + 1] = { head = true, level = g.level,
        text = string.format(Tr("%s  Level %d   %s%d stops  \194\183  %s|r"), open and "-" or "+", g.level, DIMHEX, #g.stops, zn),
        toggle = function() p.open[g.level] = not open; W.Refresh() end }
      if open then
        for k, it in ipairs(g.stops) do
          list[#list + 1] = { stop = it.st, first = (it.n == 1), n = it.n }
          local alt = false
          for _, s in ipairs(it.st.items) do
            alt = not alt
            list[#list + 1] = { step = s, alt = alt }
          end
        end
      end
    end
    if #list == 0 then list[1] = { head = true, text = Tr("No stops: pick your zones in the Zones tab.") } end
    renderTable(p.v1, list, ctx, function(row, item, c)
      if item.head then fillRow(row, item, c) else fillStopRow(row, item, c) end
    end)
    p.v1.hint:SetText(Tr("Stop = a place to go, with what to do there  |  Go = mark the stop on the map"))
  else
    -- like the quest log: by zone, and inside each zone first to turn in, then in progress, then to pick up
    local list = {}
    for _, g in ipairs(OFA.QuestList.ByZone(rows, extra)) do
      list[#list + 1] = { head = true, text = string.format("%s  -  %d quests", zoneNameOf(g.zone), #g.rows) }
      local alt = false
      for _, r in ipairs(g.rows) do
        alt = not alt
        list[#list + 1] = { row = r, alt = alt }
      end
    end
    if #list == 0 then list[1] = { head = true, text = Tr("No quests to do: pick your zones in the Zones tab.") } end
    renderTable(p.v2, list, ctx, fillRow)
    p.v2.hint:SetText(Tr("Go = mark the quest on the map  |  turned-in quests move to Completed"))
  end
end

---------------------------------------------------------------- tab: completed
local function buildCompleted(p)
  local side = p.side
  text(side, 10, 4, -2, 180, "LEFT", GOLD):SetText("COMPLETED")
  p.cnt = text(side, 16, 4, -20, 180, "LEFT", { 0.3, 0.9, 0.4 })
  text(side, 10, 4, -52, 180, "LEFT", GOLD):SetText(Tr("PROGRESS BY ZONE"))
  p.zp = {}
  for i = 1, 8 do p.zp[i] = text(side, 11, 4, -72 - (i - 1) * 17, 184) end
  makeTable(p, DONE_LAYOUT)
end

local function refreshCompleted(p)
  local ctx = OFA.ctx
  if not ctx then return end
  local done = OFA.QuestList.Completed(ctx)
  p.cnt:SetText(tostring(#done) .. Tr(" quests"))
  local zp = OFA.QuestList.ZoneProgress(ctx)
  for i, fs in ipairs(p.zp) do
    local z = zp[i]
    if z and z.total > 0 then
      local ratio = z.done / z.total
      local col = ratio >= 1 and "|cff4de66b" or (z.done > 0 and "|cffffffff" or DIMHEX)
      fs:SetText(string.format("%s%s|r  %d / %d", col, z.name, z.done, z.total))
    else
      fs:SetText("")
    end
  end
  local list = {}
  for i, r in ipairs(done) do list[#list + 1] = { row = r, alt = (i % 2 == 1) } end
  if #list == 0 then list[1] = { head = true, text = Tr("No quests completed yet.") } end
  renderTable(p, list, ctx)
  p.hint:SetText((#list > NROWS and Tr("mouse wheel to scroll  |  ") or "") .. Tr("quests you turned in (only those known to the database)"))
end

---------------------------------------------------------------- tab: zones
local function buildZones(p)
  local side = p.side
  text(side, 10, 4, -2, 180, "LEFT", GOLD):SetText(Tr("ACTIVE ZONES"))
  p.zsum = text(side, 11, 4, -20, 180)
  local hint = side:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  hint:SetPoint("TOPLEFT", 4, -50)
  hint:SetWidth(180)
  hint:SetJustifyH("LEFT")
  hint:SetText(Tr("Pick the zones of your path to 60: the route orders them by XP/hour, moving from one to the next as you level. Dungeon and class quests are always included. Zones are grouped by typical level."))
  local rec = button(side, Tr("Use the recommended path"), 180, 22, function()
    local raceID = OFA.RaceID()
    SousouPathDB.zones = OFA.ZonePicker.Path(raceID, OFA.PlayerFaction, UnitLevel("player"))
    p.banners.autoCollapse()
    OFA.Recompute()
  end)
  rec:SetPoint("TOPLEFT", 0, -150)
  p.banners = OFA.UIKit.zoneBanners(p, {
    x = 202, y = 0, w = 570, h = 366,
    isOn = function(a) return SousouPathDB.zones[a] and true or false end,
    onToggle = function(a) SousouPathDB.zones[a] = (not SousouPathDB.zones[a]) or nil; OFA.Recompute() end,
    faction = function() return OFA.PlayerFaction end,
    level = function() return UnitLevel("player") or 1 end,
  })
  p.bannersInit = false
end

local function refreshZones(p)
  local n = 0
  for _, z in ipairs(OFA.ZoneList()) do if SousouPathDB.zones[z.area] then n = n + 1 end end
  p.zsum:SetText(n > 0 and (GOLDHEX .. n .. OFF .. Tr(" selected")) or (DIMHEX .. "none" .. OFF))
  if not p.bannersInit then
    p.bannersInit = true
    p.banners.autoCollapse()
  end
  p.banners.layout()
end

---------------------------------------------------------------- tab: dungeons
local DROWS, DROWH = 5, 70

local function buildDungeons(p)
  local side, cont = p.side, p.content
  text(side, 10, 4, -2, 180, "LEFT", GOLD):SetText(Tr("RECOMMENDED NOW"))
  p.dsum = text(side, 12, 4, -20, 184)
  p.dsub = text(side, 10, 4, -38, 184, "LEFT", { 0.6, 0.6, 0.6 })
  local hint = side:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  hint:SetPoint("TOPLEFT", 4, -66)
  hint:SetWidth(180)
  hint:SetJustifyH("LEFT")
  hint:SetText(Tr("The suggestion takes into account your level and the linked quests (pre-chains included). With dungeon quests on, the planner puts them in the route. Sorted by level: mouse wheel to scroll."))

  p.drows = {}
  for i = 1, DROWS do
    local row = CreateFrame("Frame", nil, cont)
    row:SetSize(560, DROWH - 6)
    row:SetPoint("TOPLEFT", 0, -4 - (i - 1) * DROWH)
    row.bg = solid(row, "BACKGROUND", { 1, 1, 1, 0.035 })
    row.bg:SetAllPoints()
    frameBorder(row, { 0.24, 0.26, 0.36, 0.35 })
    row.name = text(row, 13, 12, -8, 300)
    row.info = text(row, 10, 12, -27, 440, "LEFT", { 0.75, 0.75, 0.75 })
    row.quests = text(row, 10, 12, -43, 300, "LEFT", { 0.75, 0.75, 0.75 })
    -- badge bottom right, under the buttons (it used to run into the Entrance button)
    row.badge = text(row, 10, 330, -43, 218, "RIGHT", GOLD)
    row.btnGo = button(row, Tr("Entrance"), 80, 22, function(self)
      if type(self.entrance) == "table" then OFA.Arrow.PointTo(self.entrance) end
    end)
    row.btnGo:SetPoint("TOPRIGHT", -100, -8)
    row.btnIgn = button(row, Tr("Ignore"), 80, 22, function(self)
      if type(self.id) ~= "string" then return end
      SousouPathDB.ignoredDungeons[self.id] = (not SousouPathDB.ignoredDungeons[self.id]) or nil
      OFA.Recompute()
    end)
    row.btnIgn:SetPoint("TOPRIGHT", -12, -8)
    p.drows[i] = row
  end
  p.doffset = 0
  p:EnableMouseWheel(true)
  p:SetScript("OnMouseWheel", function(self, delta)
    self.doffset = math.max(0, math.min(self.dmax or 0, self.doffset - delta))
    W.Refresh()
  end)
end

local function refreshDungeons(p)
  local ctx = OFA.ctx
  if not ctx then return end
  local all = OFA.Advisor.All(ctx)
  table.sort(all, function(a, b) return a.dungeon.rec[1] < b.dungeon.rec[1] end)
  local sug = OFA.suggestion
  if sug then
    p.dsum:SetText(GOLDHEX .. sug.dungeon.name .. OFF)
    p.dsub:SetText(string.format(Tr("%d linked quests, %d in log"), sug.n, #sug.active))
  else
    p.dsum:SetText(DIMHEX .. "none" .. OFF)
    p.dsub:SetText("")
  end
  p.dmax = math.max(0, #all - DROWS)
  p.doffset = math.max(0, math.min(p.doffset, p.dmax))
  for i, row in ipairs(p.drows) do
    local a = all[p.doffset + i]
    if a then
      row:Show()
      local d = a.dungeon
      row.name:SetText(d.name)
      local gray = a.ignored and 0.5 or 1
      row.name:SetTextColor(gray, gray, gray)
      local badge = ""
      if a.ignored then badge = "IGNORED"
      elseif sug and sug.dungeon.id == d.id then badge = Tr("RECOMMENDED NOW")
      elseif a.inRange then badge = Tr("in your range") end
      row.badge:SetText(badge)
      local Z = OFA.Zones[d.entrance.z]
      row.info:SetText(string.format(Tr("lvl %d-%d  |  ~%d min  |  entrance: %s %.1f, %.1f%s"), d.rec[1], d.rec[2], d.minutes,
        Z and Z.name or "?", d.entrance.x, d.entrance.y, d.verify and Tr("  (to verify)") or ""))
      row.quests:SetText(string.format(Tr("%d linked quests available, %d already in log"), #a.avail, #a.active))
      row.btnGo.entrance = { z = d.entrance.z, x = d.entrance.x, y = d.entrance.y }
      row.btnIgn.id = d.id
      row.btnIgn.label:SetText(a.ignored and Tr("Restore") or Tr("Ignore"))
    else
      row:Hide()
    end
  end
end

---------------------------------------------------------------- tab: options
local function buildOptions(p)
  local side, cont = p.side, p.content
  text(side, 10, 4, -2, 180, "LEFT", GOLD):SetText(Tr("OPTIONS"))
  local hint = side:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  hint:SetPoint("TOPLEFT", 4, -20)
  hint:SetWidth(180)
  hint:SetJustifyH("LEFT")
  hint:SetText(Tr("Drag the box and the arrow wherever you like: the position is saved. The same options are in Options > AddOns > SousouPath."))
  p.lang = OFA.UIKit.langPicker(side, 180)
  p.lang:SetPoint("TOPLEFT", 4, -110)

  local DB = function() return SousouPathDB end
  local specs = {
    { Tr("Group elite quests"), Tr("Off: only elites you outlevel by 4."),
      function() return DB().allowElite end, function(v) DB().allowElite = v; OFA.Recompute() end },
    { Tr("Blizzard waypoint"), Tr("Marker on map and tracker."),
      function() return DB().waypoint end, function(v) DB().waypoint = v; OFA.Recompute() end },
    { Tr("On-screen arrow"), Tr("With the distance to the step."),
      function() return DB().arrow end, function(v) DB().arrow = v; OFA.Recompute() end },
    { Tr("Quest item button"), Tr("Use the step's item from the box."),
      function() return DB().useItem ~= false end, function(v) DB().useItem = v; OFA.Recompute() end },
    { Tr("\"Next step\" box"), Tr("The compact HUD."),
      function() return DB().shown ~= false end, function(v) if v then OFA.UI.Show() else OFA.UI.Hide() end end },
    { Tr("Lock box and arrow"), Tr("No dragging."),
      function() return DB().locked end, function(v) DB().locked = v end },
    { Tr("Minimap button"), Tr("Shift + right-click: route."),
      function() return not DB().minimap.hide end, function(v) OFA.Minimap.SetShown(v) end },
    { Tr("Quests on the map"), Tr("Available and in progress, no grey."),
      function() return DB().pins.map end, function(v) DB().pins.map = v; OFA.MapPins.Refresh() end },
    { Tr("Quests on the minimap"), Tr("Same pins, within range."),
      function() return DB().pins.minimap end, function(v) DB().pins.minimap = v; OFA.MapPins.Refresh() end },
    { Tr("Dungeon quests"), Tr("Inside the route (group needed)."),
      function() return DB().dungeons ~= false end, function(v) DB().dungeons = v; OFA.Recompute() end },
    { Tr("Expand zones automatically"), Tr("Adds a zone when quests run out."),
      function() return DB().autoZones ~= false end, function(v) DB().autoZones = v; OFA.Recompute() end },
    { Tr("Markers on NPCs and mobs"), Tr("Star over the step NPC, skull over its mobs."),
      function() return DB().marks ~= false end, function(v) OFA.Marks.Toggle(v) end },
  }
  p.toggles = {}
  -- two columns of 6 compact cards (12 options): they must end above the style selector
  local PER_COL, STEP, CARD = 6, 37, 35
  for i, sp in ipairs(specs) do
    local col = (i <= PER_COL) and 0 or 1
    local row = (i - 1) % PER_COL
    local t = toggleRow(cont, -4 - row * STEP, sp[1], sp[2], sp[3], sp[4], CARD, 276)
    t:SetPoint("TOPLEFT", col * 288, -4 - row * STEP)
    t.label:SetWidth(230)
    t.desc:SetWidth(230)
    p.toggles[i] = t
  end

  p.style = styleSelector(cont, 12, -228, 130)
  local b1 = button(cont, Tr("Re-attach the arrow to the box"), 210, 24, function()
    DB().arrowPos = nil
    OFA.Arrow.Reanchor()
  end)
  b1:SetPoint("TOPLEFT", 10, -284)
  local b2 = button(cont, Tr("Restore ignored quests and dungeons"), 210, 24, function()
    DB().ignored = {}
    DB().ignoredDungeons = {}
    OFA.Recompute()
  end)
  b2:SetPoint("TOPLEFT", 230, -284)
  local b3 = button(cont, Tr("Run the setup wizard again"), 210, 24, function()
    OFA.Window.Toggle()
    OFA.Wizard.Open()
  end)
  b3:SetPoint("TOPLEFT", 10, -316)
  local b4 = button(cont, Tr("Open in the game's AddOns menu"), 210, 24, function() OFA.BlizzOptions.Open() end)
  b4:SetPoint("TOPLEFT", 230, -316)
end

local function refreshOptions(p)
  for _, t in ipairs(p.toggles) do t.refresh() end
  if p.lang then p.lang.refresh() end
  if p.style then p.style.refresh() end
end

---------------------------------------------------------------- window
local BUILD = { route = buildRoute, completed = buildCompleted, zones = buildZones, dungeons = buildDungeons, options = buildOptions }
local REFRESH = { route = refreshRoute, completed = refreshCompleted, zones = refreshZones, dungeons = refreshDungeons, options = refreshOptions }

local function buildHeader()
  header = CreateFrame("Frame", nil, win)
  header:SetPoint("TOPLEFT", 1, -1)
  header:SetPoint("TOPRIGHT", -1, -1)
  header:SetHeight(90)
  if header.SetClipsChildren then header:SetClipsChildren(true) end

  local base = header:CreateTexture(nil, "BACKGROUND")
  base:SetAllPoints()
  gradient(base, { 0.075, 0.094, 0.145, 1 }, { 0.16, 0.19, 0.31, 1 })

  local sun = header:CreateTexture(nil, "BORDER")
  sun:SetSize(90, 90)
  sun:SetPoint("BOTTOMRIGHT", -190, -34)
  sun:SetColorTexture(0.90, 0.73, 0.40, 0.22)
  circle(sun, header)

  -- starry sky (fixed positions, generated once)
  local seed = 7
  local function rnd() seed = (seed * 1103515245 + 12345) % 2147483648; return seed / 2147483648 end
  for i = 1, 46 do
    local st = header:CreateTexture(nil, "ARTWORK")
    local sz = (rnd() < 0.15) and 2.5 or 1.5
    st:SetSize(sz, sz)
    st:SetPoint("TOPLEFT", 280 + rnd() * 500, -4 - rnd() * 80)
    st:SetColorTexture(1, 1, 1, 0.25 + rnd() * 0.55)
  end
  local hz = solid(header, "OVERLAY", { 0.90, 0.73, 0.40, 0.30 })
  hz:SetPoint("BOTTOMLEFT", 0, 0)
  hz:SetPoint("BOTTOMRIGHT", 0, 0)
  hz:SetHeight(1)

  -- level emblem
  local ring = header:CreateTexture(nil, "ARTWORK")
  ring:SetSize(62, 62)
  ring:SetPoint("LEFT", 20, 0)
  ring:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
  circle(ring, header)
  local inner = header:CreateTexture(nil, "OVERLAY")
  inner:SetSize(54, 54)
  inner:SetPoint("CENTER", ring, "CENTER")
  inner:SetColorTexture(0.075, 0.094, 0.145, 1)
  circle(inner, header)
  header.level = header:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  if STANDARD_TEXT_FONT then header.level:SetFont(STANDARD_TEXT_FONT, 26, "") end
  header.level:SetPoint("CENTER", ring, "CENTER", 0, 0)
  header.level:SetTextColor(GOLD[1], GOLD[2], GOLD[3])

  local title = header:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  if STANDARD_TEXT_FONT then title:SetFont(STANDARD_TEXT_FONT, 24, "") end
  title:SetPoint("TOPLEFT", 96, -22)
  title:SetText("SousouPath")
  local sub = header:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  if STANDARD_TEXT_FONT then sub:SetFont(STANDARD_TEXT_FONT, 9, "") end
  sub:SetPoint("TOPLEFT", 98, -52)
  sub:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
  sub:SetText(Tr("FOREVER LEVELING PLANNER"))

  local close = button(header, "X", 26, 22, function() win:Hide() end)
  close:SetPoint("TOPRIGHT", -10, -10)
end

function W.Create()
  if win then return win end
  win = CreateFrame("Frame", "SousouPathWindow", UIParent, "BackdropTemplate")
  win:SetSize(WIN_W, WIN_H)
  win:SetPoint("CENTER")
  win:SetFrameStrata("HIGH")
  win:SetClampedToScreen(true)
  win:SetMovable(true)
  win:EnableMouse(true)
  win:RegisterForDrag("LeftButton")
  win:SetScript("OnDragStart", function(self) self:StartMoving() end)
  win:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
  if win.SetBackdrop then
    win:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    win:SetBackdropColor(0.075, 0.094, 0.145, 0.97)
    win:SetBackdropBorderColor(0.29, 0.30, 0.38, 1)
  end
  buildHeader()

  local tw = (WIN_W - 24 - (#TABS - 1) * 6) / #TABS
  for i, t in ipairs(TABS) do
    local b = CreateFrame("Button", nil, win)
    b:SetSize(tw, 28)
    b:SetPoint("TOPLEFT", 12 + (i - 1) * (tw + 6), -98)
    b.bg = solid(b, "BACKGROUND", { 0.105, 0.12, 0.175, 1 })
    b.bg:SetAllPoints()
    frameBorder(b, { 0.24, 0.26, 0.36, 0.8 })
    b.line = solid(b, "OVERLAY", GOLD)
    b.line:SetPoint("BOTTOMLEFT", 1, 1)
    b.line:SetPoint("BOTTOMRIGHT", -1, 1)
    b.line:SetHeight(2)
    b.fs = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    b.fs:SetPoint("CENTER")
    b.fs:SetWidth(tw - 6)
    if b.fs.SetWordWrap then b.fs:SetWordWrap(false) end
    b.fs:SetText(Tr(t.label))
    b.key = t.key
    b:SetScript("OnClick", function() W.SelectTab(t.key) end)
    tabButtons[t.key] = b
    panels[t.key] = newPanel()
    BUILD[t.key](panels[t.key])
  end

  local foot = win:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  foot:SetPoint("BOTTOMLEFT", 14, 10)
  foot:SetText("SousouPath v" .. (OFA.VERSION or "?") .. "  |  data: Questie (Forever)  |  /sp")
  -- share your quest facts (UI/Share.lua), and how many players the data comes from
  local share = button(win, Tr("Share data"), 110, 20, function() if OFA.Share then OFA.Share.Show() end end)
  share.bg:SetColorTexture(0.45, 0.08, 0.08, 1)
  share:SetScript("OnLeave", function(self) self.bg:SetColorTexture(0.45, 0.08, 0.08, 1) end)
  share:SetScript("OnEnter", function(self) self.bg:SetColorTexture(0.60, 0.12, 0.12, 1) end)
  share:SetPoint("BOTTOMRIGHT", -14, 6)
  local players = win:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  players:SetPoint("RIGHT", share, "LEFT", -8, 0)
  win.sharePlayers = players
  local function count() players:SetText(string.format(Tr("Community data: %d players"), OFA.Share and OFA.Share.Players() or 0)) end
  count()
  win:HookScript("OnShow", count)
  if UISpecialFrames then table.insert(UISpecialFrames, "SousouPathWindow") end
  win:Hide()
  return win
end

function W.SelectTab(key)
  W.Create()
  current = key
  for k, b in pairs(tabButtons) do
    if k == key then
      b.line:Show()
      b.bg:SetColorTexture(0.16, 0.175, 0.25, 1)
      b.fs:SetTextColor(1, 0.85, 0.4)
      panels[k]:Show()
    else
      b.line:Hide()
      b.bg:SetColorTexture(0.105, 0.12, 0.175, 1)
      b.fs:SetTextColor(0.7, 0.7, 0.7)
      panels[k]:Hide()
    end
  end
  W.Refresh()
end

-- the Recalculate button as a progress bar while the route is rebuilt
function W.ShowProgress()
  local b = W.recalc
  if not b then return end
  local f = OFA.Route and OFA.Route.Progress()
  if f then
    b.fill:SetWidth(math.max(1, 180 * f))
    b.fill:Show()
    b.label:SetText(string.format(Tr("Calculating... %d%%"), math.floor(f * 100)))
    b:Disable()
  else
    b.fill:Hide()
    b.label:SetText(Tr("Recalculate route"))
    b:Enable()
  end
end

function W.Refresh()
  if not (win and win:IsShown()) then return end
  if OFA.ctx and header and header.level then header.level:SetText(tostring(OFA.ctx.level)) end
  local fn = REFRESH[current]
  if fn and panels[current] then fn(panels[current]) end
end

function W.Toggle(tab)
  W.Create()
  if win:IsShown() and (not tab or tab == current) then
    win:Hide()
    return
  end
  win:Show()
  W.SelectTab(tab or current)
end

-- shared graphics kit (used by the wizard)
-- language of the addon's texts: a button that goes through the languages and, when the choice changes, an
-- "Apply" button that reloads the interface (the texts are built once). The names of the game follow the client.
local function langPicker(parent, w)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(w or 180, 48)
  local cap = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  cap:SetPoint("TOPLEFT", 0, 0)
  cap:SetText(Tr("Language of the texts"))
  local function nameOf(code)
    for _, l in ipairs(OFA.LANGS) do if l[1] == code then return Tr(l[2]) end end
    return code
  end
  local function index(code)
    for i, l in ipairs(OFA.LANGS) do if l[1] == code then return i end end
    return 1
  end
  local pending
  local apply
  local cycle = button(f, "", (w or 180) - 70, 22, function(self)
    local i = index(pending or (SousouPathDB and SousouPathDB.lang) or "auto") % #OFA.LANGS + 1
    pending = OFA.LANGS[i][1]
    self.label:SetText(nameOf(pending))
    if pending ~= ((SousouPathDB and SousouPathDB.lang) or "auto") then apply:Show() else apply:Hide() end
  end)
  cycle:SetPoint("TOPLEFT", 0, -16)
  apply = button(f, Tr("Apply"), 64, 22, function()
    if not pending then return end
    SousouPathDB.lang = pending
    OFA.ApplyLanguage()
    if ReloadUI then ReloadUI() end
  end)
  apply:SetPoint("LEFT", cycle, "RIGHT", 6, 0)
  apply:Hide()
  f.refresh = function()
    pending = nil
    cycle.label:SetText(nameOf((SousouPathDB and SousouPathDB.lang) or "auto"))
    apply:Hide()
  end
  f.cycle, f.apply = cycle, apply
  f.refresh()
  return f
end

OFA.UIKit = {
  solid = solid, frameBorder = frameBorder, text = text, gradient = gradient, circle = circle,
  button = button, toggleRow = toggleRow, switch = switch, styleSelector = styleSelector, GOLD = GOLD,
  langPicker = langPicker,
}
