local ADDON, OFA = ...
local Tr = OFA.T
local T = OFA.Theme
local A = {}
OFA.Arrow = A

local frame, tex, ring, dist, label, sub
local goal, detour, anchorParent
local lastWaypointKey
local acc = 0
local ARRIVE_YD, SEARCH_YD, WALK_YD_S = 10, 35, 7
local AREA_YD = 60          -- yards from the nearest spot of an area: you are in the area (the quest's map circle)
local areaAt, areaIn, areaYd = 0, false, nil

---------------------------------------------------------------- position and direction
local function zoneUi(z) local Z = OFA.Zones[z]; return Z and Z.ui end

local function worldOf(ui, x, y)
  if not (ui and C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D) then return nil end
  local ok, cont, wp = pcall(C_Map.GetWorldPosFromMapPos, ui, CreateVector2D(x / 100, y / 100))
  if not (ok and wp) then return nil end
  local okxy, wx, wy = pcall(function() return wp:GetXY() end)
  if not okxy then wx, wy = wp.x, wp.y end
  if type(wx) ~= "number" or type(wy) ~= "number" then return nil end
  return cont, wx, wy
end

-- rotation (for SetRotation) and distance in yards to the point; nil if not computable
local function direction(pos, ui, pt)
  local facing = GetPlayerFacing and GetPlayerFacing()
  if issecretvalue and issecretvalue(facing) then facing = nil end    -- hidden by the game: distance only
  if pos.z == pt.z then
    local w, h = 3500, 2333
    if C_Map and C_Map.GetMapWorldSize then
      local ok, ww, hh = pcall(C_Map.GetMapWorldSize, ui)
      if ok and type(ww) == "number" and ww > 0 then w, h = ww, hh end
    end
    local dx, dy = (pt.x - pos.x) / 100 * w, (pt.y - pos.y) / 100 * h
    return facing and (-math.atan2(dx, -dy) - facing) or nil, math.sqrt(dx * dx + dy * dy)
  end
  -- another zone on the same continent: world coordinates (x = north, y = west)
  local c1, px, py = worldOf(ui, pos.x, pos.y)
  local c2, tx, ty = worldOf(zoneUi(pt.z), pt.x, pt.y)
  if c1 and c2 and c1 == c2 then
    local north, west = tx - px, ty - py
    return facing and (-math.atan2(-west, north) - facing) or nil, math.sqrt(north * north + west * west)
  end
  return nil, nil
end
A.Direction = direction

local function fmtTime(s)
  s = math.floor(s + 0.5)
  if s >= 3600 then return string.format("%d:%02d:%02d", math.floor(s / 3600), math.floor(s / 60) % 60, s % 60) end
  return string.format("%d:%02d", math.floor(s / 60), s % 60)
end
A.FmtTime = fmtTime

---------------------------------------------------------------- frame
local function savePos(self)
  local point, _, relPoint, x, y = self:GetPoint()
  if SousouPathDB and point then SousouPathDB.arrowPos = { point, relPoint, x, y } end
end

local function ensure()
  if frame then return frame end
  frame = CreateFrame("Button", "SousouPathArrow", UIParent)
  frame:SetSize(64, 64)
  frame:SetFrameStrata("MEDIUM")
  frame:SetClampedToScreen(true)
  frame:SetMovable(true)
  frame:EnableMouse(true)
  frame:RegisterForDrag("LeftButton")
  frame:RegisterForClicks("LeftButtonUp")
  frame:SetScript("OnDragStart", function(self)
    if not (SousouPathDB and SousouPathDB.locked) then self:StartMoving() end
  end)
  frame:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); savePos(self) end)
  -- click on the arrow: next spot of the area (objectives spread over several spots)
  frame:SetScript("OnClick", function() A.NextSpot() end)

  tex = frame:CreateTexture(nil, "ARTWORK")
  tex:SetAllPoints()
  tex:SetTexture(T.MEDIA .. "arrow")
  ring = frame:CreateTexture(nil, "ARTWORK")
  ring:SetSize(56, 56)
  ring:SetPoint("CENTER")
  ring:SetTexture(T.MEDIA .. "ring")
  ring:SetVertexColor(T.green[1], T.green[2], T.green[3], 1)
  ring:Hide()

  dist = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
  T.Font(dist, 15, "OUTLINE")
  dist:SetPoint("TOP", frame, "BOTTOM", 0, -2)
  label = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  T.Font(label, 11, "OUTLINE")
  label:SetPoint("TOP", dist, "BOTTOM", 0, -2)
  label:SetWidth(260)
  label:SetWordWrap(false)
  sub = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  T.Font(sub, 10, "OUTLINE")
  sub:SetPoint("TOP", label, "BOTTOM", 0, -1)
  sub:SetTextColor(T.dim[1], T.dim[2], T.dim[3])

  frame:SetScript("OnUpdate", function(_, elapsed)
    acc = acc + elapsed
    if acc < 0.033 then return end
    acc = 0
    A.Tick()
  end)
  frame:Hide()
  return frame
end

function A.Reanchor()
  ensure()
  frame:ClearAllPoints()
  local pos = SousouPathDB and SousouPathDB.arrowPos
  if pos then
    frame:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
  else
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 160)
  end
end

function A.Anchor(parent)
  anchorParent = parent
  A.Reanchor()
end

---------------------------------------------------------------- Blizzard waypoint
local function setWaypoint(ui, x, y)
  if not (SousouPathDB and SousouPathDB.waypoint) then return end
  if not (C_Map and C_Map.SetUserWaypoint and UiMapPoint) then return end
  pcall(function()
    if C_Map.CanSetUserWaypointOnMap and not C_Map.CanSetUserWaypointOnMap(ui) then return end
    C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(ui, x / 100, y / 100))
    if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then C_SuperTrack.SetSuperTrackedUserWaypoint(true) end
  end)
end

-- waypoint on any point ("Go" buttons)
function A.PointTo(pt)
  local ui = pt and zoneUi(pt.z)
  if ui then
    local saved = SousouPathDB.waypoint
    SousouPathDB.waypoint = true
    setWaypoint(ui, pt.x, pt.y)
    SousouPathDB.waypoint = saved
  end
end

---------------------------------------------------------------- arrow target
-- g = { z, x, y, text, spots = { {x,y}, ... } (optional, area with several spots) }
function A.SetGoal(g)
  ensure()
  goal = g
  if g then g.spot = g.spot or 1 end
  local t = detour or goal
  if t and t.z then
    local key = t.z .. ":" .. math.floor(t.x * 10) .. ":" .. math.floor(t.y * 10)
    if key ~= lastWaypointKey then
      lastWaypointKey = key
      local ui = zoneUi(t.z)
      if ui then setWaypoint(ui, t.x, t.y) end
    end
  end
  if t and SousouPathDB and SousouPathDB.arrow and SousouPathDB.shown ~= false then frame:Show() else frame:Hide() end
end

-- temporary detour (nearby services): the arrow takes you there, then returns to the guide
function A.Detour(d)
  detour = d
  if d then d.since = nil end
  lastWaypointKey = nil
  A.SetGoal(goal)
  if OFA.UI then OFA.UI.Refresh() end
end
function A.GetDetour() return detour end

function A.NextSpot()
  if goal and goal.spots and #goal.spots > 1 then
    goal.spot = goal.spot % #goal.spots + 1
    goal.manual = true                -- you asked for another spot: the arrow takes you there
    local sp = goal.spots[goal.spot]
    goal.x, goal.y = sp[1], sp[2]
    lastWaypointKey = nil
    A.SetGoal(goal)
  end
end

function A.HasGoal() return goal ~= nil end

-- what the arrow shows now (tests and /sp debug): direction shown, ring shown, distance, label, line below
function A.Shown()
  if not frame then return nil end
  return { frame = frame:IsShown(), arrow = tex:IsShown(), ring = ring:IsShown(), dist = dist:GetText() or "",
    label = label:GetText() or "", sub = sub:GetText() or "" }
end

---------------------------------------------------------------- toward another zone: the transport to take
-- The step is in a zone reached by boat / zeppelin / skycutter: the arrow first takes you to where you board it
-- (Data/Transport.lua). Returns { z, x, y, mode, to, place } or nil, and the trip in words.
local legMemo = {}
function A.Leg(fromZ, toZ)
  local key = fromZ .. ":" .. toZ
  local m = legMemo[key]
  if m ~= nil then return m.dep, m.words end
  local dep, words
  local j = OFA.Router.Journey(fromZ, toZ)
  if j then
    local parts = {}
    for i, mode in ipairs(j.modes) do
      local nextZ = j.zones[i + 1]
      local Zn = OFA.Zones[nextZ]
      if mode ~= "walk" then
        parts[#parts + 1] = (OFA.Hints.MODE[mode] or mode) .. Tr(" to ") .. (Zn and Zn.name or "?")
        if not dep then
          local D = OFA.Departures or {}
          local here, there = D[fromZ .. ":" .. nextZ], D[j.zones[i] .. ":" .. nextZ]
          local d, dz = here or there, here and fromZ or j.zones[i]
          if d and d[4] then dz = d[4] end
          if d then dep = { z = dz, x = d[1], y = d[2], place = d[3], mode = mode, to = Zn and Zn.name or "?" } end
        end
      elseif i == 1 or #parts == 0 then
        parts[#parts + 1] = Tr("on foot to ") .. (Zn and Zn.name or "?")
      end
    end
    words = table.concat(parts, Tr(", then "))
  end
  legMemo[key] = { dep = dep or false, words = words }
  return dep, words
end

---------------------------------------------------------------- update (30 times per second, few operations)
function A.Tick()
  local t = detour or goal
  if not t then frame:Hide(); return end
  -- an instruction with no place (use the Hearthstone, abandon a quest): text only, the arrow stays visible
  if not t.z then
    tex:Hide(); ring:Hide()
    dist:SetText("")
    label:SetText(t.text or "")
    sub:SetText(t.sub or "")
    return
  end
  local pos, ui = OFA.GetPlayerPos()
  if not pos then
    tex:Hide(); ring:Hide()
    dist:SetText("")
    label:SetText(t.text or "")
    sub:SetText(t.z and OFA.Zones[t.z] and (Tr("Go to ") .. OFA.Zones[t.z].name) or "")
    return
  end
  local rot, yd = direction(pos, ui, t)
  label:SetText(t.text or "")
  -- step in another zone reached by a transport: first to where you board it
  if t.z and t.z ~= pos.z and not detour then
    local dep, words = A.Leg(pos.z, t.z)
    if dep then
      local mode = OFA.Hints.MODE[dep.mode] or dep.mode
      local drot, dyd = direction(pos, ui, dep)
      if dyd then
        if dyd <= SEARCH_YD then
          tex:Hide(); ring:Show()
          dist:SetText(Tr("Take the ") .. mode)
          dist:SetTextColor(T.green[1], T.green[2], T.green[3])
          sub:SetText(Tr("to ") .. dep.to)
          return
        end
        ring:Hide()
        dist:SetTextColor(1, 1, 1)
        dist:SetText(string.format("%d yd", dyd))
        sub:SetText(mode:sub(1, 1):upper() .. mode:sub(2) .. Tr(" to ") .. dep.to .. " (" .. dep.place .. ")")
        if drot then
          tex:Show(); tex:SetRotation(drot)
          tex:SetVertexColor(0.55, 0.80, 1.00, 1)
        else
          tex:Hide()
        end
        return
      end
    end
    if not yd then
      tex:Hide(); ring:Hide()
      dist:SetText("")
      local Z = OFA.Zones[t.z]
      sub:SetText(words and words ~= "" and words:sub(1, 1):upper() .. words:sub(2) or (Z and (Tr("Go to ") .. Z.name) or ""))
      return
    end
  end
  if not yd then
    tex:Hide(); ring:Hide()
    dist:SetText("")
    local Z = OFA.Zones[t.z]
    sub:SetText(Z and (Tr("Go to ") .. Z.name) or "")
    return
  end
  local spots = (not detour) and t.spots
  -- an area with several spots: you are "in it" when any spot is close, wherever you walk inside it (no "move
  -- to the next spot" while you are in the circle). Outside, the arrow points to the nearest spot.
  if spots and #spots > 0 and t.z == pos.z and not t.manual then
    local now = GetTime and GetTime() or 0
    if now - areaAt >= 0.5 then
      areaAt = now
      local bd, bp
      for _, p in ipairs(spots) do
        local d = OFA.Router.dist(pos, { z = t.z, x = p[1], y = p[2] })
        if not bd or d < bd then bd, bp = d, p end
      end
      areaIn, areaYd = bd ~= nil and bd <= AREA_YD, bd
      if bp and not areaIn and (bp[1] ~= t.x or bp[2] ~= t.y) then
        t.x, t.y = bp[1], bp[2]
        lastWaypointKey = nil
        rot, yd = direction(pos, ui, t)
      end
    end
    if areaIn then yd = 0 end
  end
  if yd and (yd <= ARRIVE_YD or (spots and yd <= SEARCH_YD)) then
    tex:Hide(); ring:Show()
    if spots then
      dist:SetText(Tr("Search here"))
      sub:SetText(#spots > 1 and Tr("You are in the area  \194\183  click: another spot") or Tr("You are in the area"))
    else
      dist:SetText(Tr("Arrived"))
      sub:SetText("")
    end
    dist:SetTextColor(T.green[1], T.green[2], T.green[3])
    if detour then
      detour.since = detour.since or GetTime()
      if GetTime() - detour.since > 4 then A.Detour(nil) end
    end
    return
  end
  ring:Hide()
  dist:SetTextColor(1, 1, 1)
  dist:SetText(string.format("%d yd", yd))
  local secs = yd / WALK_YD_S
  sub:SetText(secs >= 60 and (fmtTime(secs) .. Tr(" on foot")) or "")
  if rot then
    tex:Show()
    tex:SetRotation(rot)
    local c = detour and T.npc or T.gold
    tex:SetVertexColor(c[1], c[2], c[3], 1)
  else
    tex:Hide()
  end
end
