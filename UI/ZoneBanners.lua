local ADDON, OFA = ...
local Tr = OFA.T
local K = OFA.UIKit
local GOLD = K.GOLD
local solid, text = K.solid, K.text

-- Accordion groups: bands defined in Core/Profiles.lua (by the zone's TYPICAL level = center of its range)
local GROUPS = OFA.ZoneBands
local CONT = OFA.TT({ K = "Kalimdor", E = "Eastern Kingdoms" })
local FACT = {
  A = { "Alliance", 0.55, 0.75, 1.00 },
  H = { "Horde", 1.00, 0.55, 0.50 },
  B = { "Alliance & Horde", 0.85, 0.70, 0.30 },
}
local BH, HH, GAP = 76, 28, 6
local IMG_ASPECT = 2           -- Media/zones/<area>.tga: 256x128
local NAVY = { 0.043, 0.035, 0.063 }   -- obsidian (Grimoire style), under and over the zone art

---------------------------------------------------------------- zone image
-- Original illustrations in Media/zones/<areaID>.tga (tools/make_zone_art.py). To use your own screenshots just
-- replace the file with one of the same name (TGA 256x128) and reload the UI.
local function zoneArt(area)
  local M = (OFA.Theme and OFA.Theme.MEDIA) or ("Interface\\AddOns\\" .. ADDON .. "\\Media\\")
  return M .. "zones\\" .. area
end

-- "cover" crop: fills the card without distortion, keeping the lower band (the landscape)
local function coverCoords(w, h)
  local a = w / h
  if a >= IMG_ASPECT then
    local v = IMG_ASPECT / a
    local top = (1 - v) * 0.62
    return 0, 1, top, top + v
  end
  local u = a / IMG_ASPECT
  local left = (1 - u) / 2
  return left, left + u, 0, 1
end

local function makeBorder(f, layer)
  local edges = {}
  local function edge(p1, p2, w, h)
    local t = solid(f, layer or "BORDER", { 0.173, 0.149, 0.220, 1 })
    t:SetPoint(p1)
    t:SetPoint(p2)
    if w then t:SetWidth(w) end
    if h then t:SetHeight(h) end
    edges[#edges + 1] = t
  end
  edge("TOPLEFT", "TOPRIGHT", nil, 1)
  edge("BOTTOMLEFT", "BOTTOMRIGHT", nil, 1)
  edge("TOPLEFT", "BOTTOMLEFT", 1, nil)
  edge("TOPRIGHT", "BOTTOMRIGHT", 1, nil)
  return edges
end

local function setBorder(edges, r, g, b, a, w)
  for i, t in ipairs(edges) do
    t:SetColorTexture(r, g, b, a or 1)
    if i <= 2 then t:SetHeight(w or 1) else t:SetWidth(w or 1) end
  end
end

---------------------------------------------------------------- component
-- o: x, y, w, h, isOn(area), onToggle(area), faction() (optional), level() (optional)
function K.zoneBanners(parent, o)
  local B = { collapsed = {}, offset = 0, contentH = 0, banners = {}, headers = {}, places = {} }
  local vp = CreateFrame("Frame", nil, parent)
  vp:SetSize(o.w, o.h)
  vp:SetPoint("TOPLEFT", o.x, o.y)
  if vp.SetClipsChildren then vp:SetClipsChildren(true) end
  local bw = (o.w - 12 - GAP) / 2

  -- thin scrollbar
  local track = solid(vp, "ARTWORK", { 1, 1, 1, 0.06 })
  track:SetPoint("TOPRIGHT", 0, 0)
  track:SetPoint("BOTTOMRIGHT", 0, 0)
  track:SetWidth(4)
  local thumb = solid(vp, "OVERLAY", { GOLD[1], GOLD[2], GOLD[3], 0.7 })
  thumb:SetWidth(4)
  thumb:SetHeight(30)
  thumb:SetPoint("TOPRIGHT", 0, 0)

  local function groupSelected(zones)
    local n = 0
    for _, z in ipairs(zones) do if o.isOn(z.area) then n = n + 1 end end
    return n
  end

  local function newHeader(g)
    local h = CreateFrame("Button", nil, vp)
    h:SetSize(o.w - 10, HH)
    h.bg = solid(h, "BACKGROUND", { GOLD[1], GOLD[2], GOLD[3], 0.12 })
    h.bg:SetAllPoints()
    h.hbar = solid(h, "OVERLAY", GOLD)
    h.hbar:SetSize(10, 2)
    h.hbar:SetPoint("LEFT", 12, 0)
    h.vbar = solid(h, "OVERLAY", GOLD)
    h.vbar:SetSize(2, 10)
    h.vbar:SetPoint("LEFT", 16, 0)
    h.label = text(h, 12, 34, -(HH - 12) / 2, 220, "LEFT", { 1, 0.85, 0.4 })
    h.count = text(h, 10, o.w - 180, -(HH - 10) / 2, 160, "RIGHT", { 0.75, 0.75, 0.75 })
    h.group = g
    h:SetScript("OnEnter", function() h.bg:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.2) end)
    h:SetScript("OnLeave", function() h.bg:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.12) end)
    h:SetScript("OnClick", function()
      B.collapsed[g.key] = not B.collapsed[g.key]
      B.layout()
    end)
    return h
  end
  for _, g in ipairs(GROUPS) do B.headers[g.key] = newHeader(g) end

  local function newBanner(z)
    local b = CreateFrame("Button", nil, vp)
    b:SetSize(bw, BH)
    b.bg = solid(b, "BACKGROUND", { NAVY[1], NAVY[2], NAVY[3], 1 })
    b.bg:SetAllPoints()
    -- full-card image
    b.img = b:CreateTexture(nil, "BORDER")
    b.img:SetPoint("TOPLEFT", 1, -1)
    b.img:SetPoint("BOTTOMRIGHT", -1, 1)
    b.img:SetTexture(zoneArt(z.area))
    b.img:SetTexCoord(coverCoords(bw - 2, BH - 2))
    -- night-blue fade from the left: text stays readable, the landscape shows on the right
    b.fade = b:CreateTexture(nil, "ARTWORK")
    b.fade:SetPoint("TOPLEFT", 1, -1)
    b.fade:SetPoint("BOTTOMRIGHT", -1, 1)
    b.fade:SetTexture((OFA.Theme and OFA.Theme.MEDIA or "") .. "fade")
    b.fade:SetVertexColor(NAVY[1], NAVY[2], NAVY[3], 0.94)
    b.shade = solid(b, "ARTWORK", { 0, 0, 0, 0 })      -- veil for unselected zones
    b.shade:SetPoint("TOPLEFT", 1, -1)
    b.shade:SetPoint("BOTTOMRIGHT", -1, 1)
    b.edges = makeBorder(b, "OVERLAY")
    b.name = text(b, 14, 12, -12, bw - 50, "LEFT", { 0.97, 0.97, 0.97 })
    b.sub = text(b, 10, 12, -32, bw - 40, "LEFT", { 0.80, 0.83, 0.90 })
    b.fac = text(b, 10, 12, -48, bw - 40)
    for _, fs in ipairs({ b.name, b.sub, b.fac }) do
      if fs.SetShadowColor then fs:SetShadowColor(0, 0, 0, 1); fs:SetShadowOffset(1, -1) end
    end
    -- "selected" badge: gold ring with a tick
    b.check = b:CreateTexture(nil, "OVERLAY")
    b.check:SetSize(20, 20)
    b.check:SetPoint("TOPRIGHT", -8, -8)
    b.check:SetTexture((OFA.Theme and OFA.Theme.MEDIA or "") .. "ring")
    b.check:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], 1)
    b.checkIn = b:CreateTexture(nil, "OVERLAY")
    b.checkIn:SetSize(14, 14)
    b.checkIn:SetPoint("CENTER", b.check, "CENTER")
    if OFA.Theme and OFA.Theme.SetIcon then OFA.Theme.SetIcon(b.checkIn, "check", GOLD) end
    b.zone = z

    local Z = OFA.Zones[z.area] or {}
    b.name:SetText(z.name)
    b.sub:SetText(string.format(Tr("%s  \194\183  lvl %d-%d"), CONT[Z.cont] or "?", z.min, z.max))
    local f = FACT[z.faction] or FACT.B
    b.fac:SetText(Tr(f[1]))
    b.fac:SetTextColor(f[2], f[3], f[4])

    b:SetScript("OnEnter", function() b.hover = true; B.paint(b) end)
    b:SetScript("OnLeave", function() b.hover = false; B.paint(b) end)
    b:SetScript("OnClick", function()
      o.onToggle(z.area)
      B.layout()
    end)
    return b
  end

  function B.paint(b)
    local on = o.isOn(b.zone.area)
    if on then
      setBorder(b.edges, GOLD[1], GOLD[2], GOLD[3], 1, 2)
      b.shade:SetColorTexture(0, 0, 0, 0)
      b.img:SetVertexColor(1, 1, 1, 1)
      b.check:Show(); b.checkIn:Show()
      b.name:SetTextColor(1, 0.9, 0.62)
    else
      local e = b.hover and 0.55 or 0.30
      setBorder(b.edges, e, e + 0.02, e + 0.10, 1, 1)
      b.shade:SetColorTexture(NAVY[1], NAVY[2], NAVY[3], b.hover and 0.15 or 0.42)
      local v = b.hover and 0.95 or 0.72
      b.img:SetVertexColor(v, v, v, 1)
      b.check:Hide(); b.checkIn:Hide()
      b.name:SetTextColor(0.97, 0.97, 0.97)
    end
  end

  local function applyScroll()
    local maxOff = math.max(0, B.contentH - o.h)
    B.offset = math.max(0, math.min(B.offset, maxOff))
    for _, p in ipairs(B.places) do
      local y = p.y - B.offset
      if y + p.h < 0 or y > o.h then
        p.f:Hide()
      else
        p.f:ClearAllPoints()
        p.f:SetPoint("TOPLEFT", vp, "TOPLEFT", p.x, -y)
        p.f:Show()
      end
    end
    local frac = (B.contentH > 0) and math.min(1, o.h / B.contentH) or 1
    local thumbH = math.max(20, o.h * frac)
    thumb:SetHeight(thumbH)
    thumb:ClearAllPoints()
    local ty = (maxOff > 0) and ((o.h - thumbH) * B.offset / maxOff) or 0
    thumb:SetPoint("TOPRIGHT", 0, -ty)
    if maxOff > 0 then thumb:Show(); track:Show() else thumb:Hide(); track:Hide() end
  end

  function B.layout()
    local faction = o.faction and o.faction() or nil
    local zones = OFA.ZoneList(faction)
    local groups = {}
    for _, g in ipairs(GROUPS) do groups[g.key] = {} end
    local lvl = o.level and o.level() or nil
    B.hidden = 0
    for _, z in ipairs(zones) do
      -- zones whose whole range is below your level are not offered (nothing to level there)
      if OFA.ZonePicker.Useful(OFA.Zones[z.area] or z, lvl) then table.insert(groups[OFA.ZoneBand(z)], z)
      else B.hidden = B.hidden + 1 end
    end
    for _, h in pairs(B.headers) do h:Hide() end
    for _, b in pairs(B.banners) do b:Hide() end
    B.places = {}
    local y = 0
    for _, g in ipairs(GROUPS) do
      local zs = groups[g.key]
      if #zs > 0 then
        local h = B.headers[g.key]
        h.label:SetText(Tr(g.label))
        local n = groupSelected(zs)
        h.count:SetText(n > 0 and (n .. Tr(" selected  |  ") .. #zs .. Tr(" zones")) or (#zs .. Tr(" zones")))
        if B.collapsed[g.key] then h.vbar:Show() else h.vbar:Hide() end
        B.places[#B.places + 1] = { f = h, x = 0, y = y, h = HH }
        y = y + HH + GAP
        if not B.collapsed[g.key] then
          for i, z in ipairs(zs) do
            local b = B.banners[z.area]
            if not b then b = newBanner(z); B.banners[z.area] = b end
            B.paint(b)
            local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
            B.places[#B.places + 1] = { f = b, x = col * (bw + GAP), y = y + row * (BH + GAP), h = BH }
          end
          y = y + math.ceil(#zs / 2) * (BH + GAP)
        end
        y = y + 4
      end
    end
    B.contentH = y
    applyScroll()
  end

  -- on open: the group for your level is expanded, the others collapsed
  function B.autoCollapse()
    local lvl = o.level and o.level() or 1
    local open = (lvl < 20 and 1) or (lvl < 30 and 2) or (lvl < 45 and 3) or 4
    for _, g in ipairs(GROUPS) do B.collapsed[g.key] = (g.key ~= open) end
    B.offset = 0
  end

  vp:EnableMouseWheel(true)
  vp:SetScript("OnMouseWheel", function(_, delta)
    B.offset = B.offset - delta * 56
    applyScroll()
  end)
  B.frame = vp
  return B
end
