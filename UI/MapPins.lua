local ADDON, OFA = ...
local Tr = OFA.T
local P = OFA.Pins
local M = {}
OFA.MapPins = M

local Th, Sk = OFA.Theme, OFA.Skin
local NAVY = { 0.07, 0.09, 0.15 }
local TYPE_COLOR = { kill = { 0.58, 0.79, 1.0 }, item = { 0.78, 0.68, 1.0 } }
-- pin look, same family as the box: disc + thin dark rim + monochrome icon from our atlas
local LOOK = {
  avail   = { bg = { 0.878, 0.698, 0.353 }, rim = NAVY, icon = "pickup", ic = NAVY },
  dungeon = { bg = { 1.00, 0.55, 0.25 }, rim = NAVY, icon = "pickup", ic = NAVY },
  turnin  = { bg = { 0.878, 0.698, 0.353 }, rim = NAVY, icon = "turnin", ic = NAVY },
  ready   = { bg = { 0.33, 0.38, 0.50 }, rim = NAVY, icon = "turnin", ic = { 0.88, 0.90, 0.96 } },
}

---------------------------------------------------------------- pin + tooltip
local function newPin(parent, size)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(size, size)
  b:RegisterForClicks("LeftButtonUp")
  b.rim = b:CreateTexture(nil, "BORDER")
  b.rim:SetTexture(Sk.M("disc"))
  b.rim:SetPoint("CENTER")
  b.bg = b:CreateTexture(nil, "ARTWORK")
  b.bg:SetTexture(Sk.M("disc"))
  b.bg:SetPoint("CENTER")
  b.icon = b:CreateTexture(nil, "OVERLAY")
  b.icon:SetPoint("CENTER")
  b:SetScript("OnEnter", function(self) self:SetScale((self.baseScale or 1) * 1.2); M.Tooltip(self) end)
  b:SetScript("OnLeave", function(self) self:SetScale(self.baseScale or 1); GameTooltip:Hide() end)
  b:SetScript("OnClick", function(self)
    if type(self.data) == "table" then OFA.Arrow.PointTo(self.data) end
  end)
  b.base = size
  return b
end

local function style(b, pin)
  b.data = pin
  local s = b.base
  if pin.icon == "objective" then
    -- objective area: navy disc, coloured rim and icon (sword = kill, bag = item)
    local c = TYPE_COLOR[pin.t] or Th.gold
    s = math.floor(b.base * 0.9 + 0.5)
    b.rim:SetSize(s + 3, s + 3); b.rim:SetVertexColor(c[1], c[2], c[3], 1)
    b.bg:SetSize(s, s); b.bg:SetVertexColor(NAVY[1], NAVY[2], NAVY[3], 1)
    Th.SetIcon(b.icon, (pin.t == "kill" and "kill") or (pin.t == "item" and "item") or "pin", c)
    b.icon:SetSize(s * 0.6, s * 0.6)
  else
    local L = LOOK[pin.icon] or LOOK.avail
    b.rim:SetSize(s + 3, s + 3); b.rim:SetVertexColor(L.rim[1], L.rim[2], L.rim[3], 1)
    b.bg:SetSize(s, s); b.bg:SetVertexColor(L.bg[1], L.bg[2], L.bg[3], 1)
    Th.SetIcon(b.icon, L.icon, L.ic)
    b.icon:SetSize(s * 0.62, s * 0.62)
  end
end

-- translucent halo over an objective area (world map only)
local function styleArea(slot, pin, w, h)
  if pin.icon ~= "objective" or not pin.r then
    if slot.area then slot.area:Hide(); slot.areaLine:Hide() end
    return
  end
  if not slot.area then
    slot.area = slot:CreateTexture(nil, "BACKGROUND")
    slot.area:SetTexture(Sk.M("disc"))
    slot.area:SetPoint("CENTER")
    slot.areaLine = slot:CreateTexture(nil, "BORDER")
    slot.areaLine:SetTexture(Sk.M("roundline"))
    slot.areaLine:SetPoint("CENTER")
  end
  local c = TYPE_COLOR[pin.t] or Th.gold
  local d = math.max(22, math.min(220, pin.r / 100 * (w + h)))     -- diameter in canvas pixels
  slot.area:SetSize(d, d); slot.area:SetVertexColor(c[1], c[2], c[3], 0.14); slot.area:Show()
  slot.areaLine:SetSize(d, d); slot.areaLine:SetVertexColor(c[1], c[2], c[3], 0.45); slot.areaLine:Show()
end

-- tooltip: NPC in green, [level D] title + XP, instance, quest text
function M.Tooltip(b)
  local pin, ctx = b.data, OFA.ctx
  if type(pin) ~= "table" or not ctx then return end
  GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
  if pin.npc then GameTooltip:AddLine(pin.npc, 0.2, 1, 0.2) end
  for i, e in ipairs(pin.entries) do
    if i > 6 then
      GameTooltip:AddLine("+" .. (#pin.entries - 6) .. Tr(" more quests"), 0.6, 0.6, 0.6)
      break
    end
    local q = e.q
    local ql = (q.lvl and q.lvl > 0) and q.lvl or ctx.level
    local r, g, bl = P.DiffColor(ql, ctx.level, ctx.greenRange)
    local left = P.Tag(q, ctx.level) .. " " .. q.name
    if e.kind == "avail" then
      local right = P.XPText(q, ctx)
      if q.inst then right = right .. Tr(" (Dungeon)") end
      GameTooltip:AddDoubleLine(left, right, r, g, bl, 1, 0.82, 0)
      local d = q.inst and OFA.DungeonById[q.inst]
      if d then
        GameTooltip:AddLine(Tr("Instance: ") .. d.name, 0.7, 0.7, 0.7)
      elseif q.chain and OFA.DungeonById[q.chain] then
        GameTooltip:AddLine(Tr("Chain for: ") .. OFA.DungeonById[q.chain].name, 0.7, 0.7, 0.7)
      end
      if q.txt then GameTooltip:AddLine(q.txt, 1, 1, 1, true) end
      for _, rp in ipairs(q.rep or {}) do
        GameTooltip:AddLine("+" .. rp[2] .. " " .. ((OFA.FactionNames and OFA.FactionNames[rp[1]]) or (Tr("faction ") .. rp[1])), 0.55, 0.55, 1)
      end
      if e.planned then GameTooltip:AddLine(Tr("In your plan"), 0.85, 0.68, 0.25) end
    elseif e.kind == "turnin" then
      GameTooltip:AddDoubleLine(left, Tr("Turn in"), r, g, bl, 0.3, 0.9, 0.4)
    elseif e.kind == "ready" then
      GameTooltip:AddDoubleLine(left, Tr("In progress"), r, g, bl, 0.6, 0.6, 0.6)
    else
      GameTooltip:AddLine(left, r, g, bl)
      if e.what then
        local cnt = (e.have and e.need and e.need > 0) and ("  " .. e.have .. "/" .. e.need) or ""
        local verb = (e.t == "kill" and Tr("Kill ")) or (e.t == "item" and Tr("Collect ")) or ""
        GameTooltip:AddLine("   " .. verb .. e.what .. cnt, 0.8, 0.8, 0.8)
      end
    end
  end
  GameTooltip:AddLine(Tr("Click: waypoint"), 0.5, 0.5, 0.5)
  GameTooltip:Show()
end

local function pinsOn(which)
  local DB = SousouPathDB
  return DB and DB.pins and DB.pins[which] and OFA.pinsData
end

---------------------------------------------------------------- world map
local world = { slots = {}, hooked = false, count = 0 }

local function canvasScale()
  local sc
  if WorldMapFrame and WorldMapFrame.GetCanvasScale then
    local ok, v = pcall(WorldMapFrame.GetCanvasScale, WorldMapFrame)
    if ok then sc = v end
  end
  if type(sc) ~= "number" or sc <= 0 then sc = 1 end
  return sc
end

local function tryHookWorld()
  if world.hooked then return true end
  if not (WorldMapFrame and WorldMapFrame.GetCanvas) then return false end
  local ok, err = pcall(function()
    local canvas = WorldMapFrame:GetCanvas()
    world.canvas = canvas
    world.overlay = CreateFrame("Frame", nil, canvas)
    world.overlay:SetAllPoints(canvas)
    local lvl = canvas:GetFrameLevel()
    if type(lvl) ~= "number" then lvl = 1 end
    world.overlay:SetFrameLevel(lvl + 50)
    hooksecurefunc(WorldMapFrame, "OnMapChanged", function() M.RefreshWorld() end)
    WorldMapFrame:HookScript("OnShow", function() M.RefreshWorld() end)
    world.overlay:SetScript("OnUpdate", function(_, el)
      world.acc = (world.acc or 0) + el
      if world.acc < 0.25 then return end
      world.acc = 0
      M.UpdateWorldScale()
    end)
  end)
  world.hooked = ok
  if not ok then world.err = tostring(err) end
  return ok
end

function M.UpdateWorldScale()
  if not world.hooked then return end
  local sc = canvasScale()
  for i = 1, world.count do
    local s = world.slots[i]
    if s then s.btn.baseScale = 1 / sc; s.btn:SetScale(1 / sc) end
  end
end

---------------------------------------------------------------- drawn route (dashed line)
local dashes, nd = {}, 0
local DASH, GAP, MAX_DASH = 9, 7, 220

local function hideDashes()
  for i = 1, #dashes do dashes[i]:Hide() end
  nd = 0
end

local function dash(x1, y1, x2, y2)
  if nd >= MAX_DASH or not world.overlay.CreateLine then return end
  nd = nd + 1
  local l = dashes[nd]
  if not l then
    l = world.overlay:CreateLine(nil, "OVERLAY")
    l:SetThickness(2.5)
    l:SetColorTexture(0.878, 0.698, 0.353, 0.85)
    dashes[nd] = l
  end
  l:SetStartPoint("TOPLEFT", world.overlay, x1, y1)
  l:SetEndPoint("TOPLEFT", world.overlay, x2, y2)
  l:Show()
end

local function drawRoute(zone, w, h)
  hideDashes()
  if not (SousouPathDB and SousouPathDB.pins and SousouPathDB.pins.route ~= false and OFA.Guide) then return end
  local pts = {}
  local pos = OFA.GetPlayerPos()
  if pos and pos.z == zone then pts[1] = { pos.x, pos.y } end
  for i, st in ipairs(OFA.Guide.List()) do
    if i > 6 then break end
    if st.z == zone then pts[#pts + 1] = { st.x, st.y } end
  end
  for i = 2, #pts do
    local x1, y1 = pts[i - 1][1] / 100 * w, -pts[i - 1][2] / 100 * h
    local x2, y2 = pts[i][1] / 100 * w, -pts[i][2] / 100 * h
    local dx, dy = x2 - x1, y2 - y1
    local len = math.sqrt(dx * dx + dy * dy)
    if len > 1 then
      local ux, uy, d = dx / len, dy / len, 0
      while d < len do
        local e = math.min(len, d + DASH)
        dash(x1 + ux * d, y1 + uy * d, x1 + ux * e, y1 + uy * e)
        d = e + GAP
      end
    end
  end
end

function M.RefreshWorld()
  if not tryHookWorld() then return end
  for _, s in ipairs(world.slots) do s:Hide() end
  world.count = 0
  if not pinsOn("map") then hideDashes(); return end
  if not WorldMapFrame:IsShown() then return end
  local id = WorldMapFrame.GetMapID and WorldMapFrame:GetMapID()
  local zone = OFA.uiToZone[id]
  if not zone then return end
  local w, h = world.canvas:GetWidth(), world.canvas:GetHeight()
  if type(w) ~= "number" or type(h) ~= "number" or w <= 0 then return end
  local okr, er = pcall(drawRoute, zone, w, h)
  if not okr then world.routeErr = tostring(er) end
  local sc = canvasScale()
  local n = 0
  for _, pin in ipairs(OFA.pinsData) do
    if pin.z == zone then
      n = n + 1
      local slot = world.slots[n]
      if not slot then
        slot = CreateFrame("Frame", nil, world.overlay)
        slot:SetSize(1, 1)
        slot.btn = newPin(slot, 18)
        slot.btn:SetPoint("CENTER", slot, "CENTER")
        world.slots[n] = slot
      end
      slot:ClearAllPoints()
      slot:SetPoint("CENTER", world.overlay, "TOPLEFT", pin.x / 100 * w, -pin.y / 100 * h)
      style(slot.btn, pin)
      styleArea(slot, pin, w, h)
      slot.btn.baseScale = 1 / sc
      slot.btn:SetScale(1 / sc)
      slot:Show()
    end
  end
  world.count = n
end

---------------------------------------------------------------- minimap
local mini = { pins = {}, acc = 0, count = 0 }
local MINI_MAX = 12
local OUTDOOR_DIAM = { [0] = 466.67, 400, 333.33, 266.67, 200, 133.33 }   -- yards (diameter) per zoom level

local function minimapRadius()
  if C_Minimap and C_Minimap.GetViewRadius then
    local ok, r = pcall(C_Minimap.GetViewRadius)
    if ok and type(r) == "number" and r > 0 then return r end
  end
  local z = Minimap:GetZoom()
  if type(z) ~= "number" then z = 3 end
  return (OUTDOOR_DIAM[z] or 266.67) / 2
end

local function minimapTick()
  local function hideAll()
    for _, b in ipairs(mini.pins) do b:Hide() end
    mini.count = 0
  end
  if not pinsOn("minimap") then hideAll(); return end
  local pos, ui = OFA.GetPlayerPos()
  if not pos then hideAll(); return end
  local w, h = 3500, 2333
  if C_Map and C_Map.GetMapWorldSize then
    local ok, ww, hh = pcall(C_Map.GetMapWorldSize, ui)
    if ok and type(ww) == "number" and ww > 0 then w, h = ww, hh end
  end
  local radius = minimapRadius()
  local pxr = Minimap:GetWidth()
  if type(pxr) ~= "number" then pxr = 140 end
  pxr = pxr / 2
  local rotate = GetCVar and GetCVar("rotateMinimap") == "1"
  local f = 0
  if rotate and GetPlayerFacing then
    f = GetPlayerFacing()
    if type(f) ~= "number" then f = 0 end
  end
  local cosf, sinf = math.cos(f), math.sin(f)
  local lim = radius * 0.92
  -- quests of the step shown in the box: their objective stays visible at the edge when out of range
  local current = {}
  local st = OFA.Guide and OFA.Guide.Shown and OFA.Guide.Shown()
  if st then for _, it in ipairs(st.items or {}) do if it.q then current[it.q] = true end end end
  local cand = {}
  for _, pin in ipairs(OFA.pinsData) do
    if pin.z == pos.z then
      local px, py = pin.x, pin.y
      if pin.icon == "objective" and pin.spots then
        -- the spot of the area closest to you, not the centre
        local bd
        for _, p in ipairs(pin.spots) do
          local d = (p[1] - pos.x) ^ 2 + (p[2] - pos.y) ^ 2
          if not bd or d < bd then bd, px, py = d, p[1], p[2] end
        end
      end
      local dx = (px - pos.x) / 100 * w
      local dy = -(py - pos.y) / 100 * h            -- north positive
      local dist = math.sqrt(dx * dx + dy * dy)
      local isCur = false
      for _, e in ipairs(pin.entries) do if current[e.q.id] then isCur = true; break end end
      if dist <= lim or (isCur and pin.icon == "objective") then
        cand[#cand + 1] = { pin = pin, dx = dx, dy = dy, dist = dist, cur = isCur }
      end
    end
  end
  -- not too many: the current step first, then the closest ones
  table.sort(cand, function(a, b)
    if a.cur ~= b.cur then return a.cur end
    return a.dist < b.dist
  end)
  local n = 0
  for _, c in ipairs(cand) do
    if n >= MINI_MAX then break end
    local dx, dy, edge = c.dx, c.dy, false
    if c.dist > lim then dx, dy, edge = dx / c.dist * lim, dy / c.dist * lim, true end   -- edge marker
    if rotate then dx, dy = dx * cosf + dy * sinf, -dx * sinf + dy * cosf end
    n = n + 1
    local b = mini.pins[n]
    if not b then
      b = newPin(Minimap, 13)
      local lvl = Minimap:GetFrameLevel()
      if type(lvl) == "number" then b:SetFrameLevel(lvl + 5) end
      mini.pins[n] = b
    end
    style(b, c.pin)
    b.baseScale = edge and 0.8 or 1
    b:SetScale(b.baseScale)
    b:SetAlpha(edge and 0.6 or 1)
    b:ClearAllPoints()
    b:SetPoint("CENTER", Minimap, "CENTER", dx * pxr / radius / b.baseScale, dy * pxr / radius / b.baseScale)
    b:Show()
  end
  for i = n + 1, #mini.pins do mini.pins[i]:Hide() end
  mini.count = n
end

local driver
function M.Init()
  if driver then return end
  driver = CreateFrame("Frame")
  driver:SetScript("OnUpdate", function(_, el)
    mini.acc = mini.acc + el
    if mini.acc < 0.1 then return end
    mini.acc = 0
    minimapTick()
  end)
  tryHookWorld()
end

function M.Refresh()
  M.Init()
  M.RefreshWorld()
  minimapTick()
end

function M.MiniTick() minimapTick() end
function M.MiniPins() return mini.pins, mini.count end

function M.Stats()
  return { routeErr = world.routeErr, dashes = nd, world = world.count, mini = mini.count, hooked = world.hooked, err = world.err, pins = OFA.pinsData and #OFA.pinsData or 0 }
end

function M.FirstButton()
  local s = world.slots[1]
  return s and s.btn or mini.pins[1]
end
