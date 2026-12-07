local ADDON, OFA = ...
-- Box styles (skins). A = "Grimoire" (default, as the main window), B = "Classic WoW", C = "Minimal glass".
-- Only colors, fonts and decorations change: the content of the box is the same in every style.
local Sk = {}
OFA.Skin = Sk

local function M(name) return "Interface\\AddOns\\" .. ADDON .. "\\Media\\" .. name end

Sk.ORDER = { "A", "B", "C" }
Sk.LIST = {
  A = {
    name = "Grimoire", desc = "Obsidian card with burnished gold, as the main window",
    font = nil,                                     -- game font
    titleFont = "Interface\\AddOns\\" .. ADDON .. "\\Media\\fonts\\Cinzel-Bold.ttf",
    radius = 10, shadow = true,
    bg = { 0.063, 0.051, 0.090, 0.93 }, edge = { 0.420, 0.322, 0.149, 1 },
    head = { 0.110, 0.086, 0.141, 1 }, headFade = { 0.063, 0.051, 0.090, 1 }, headLine = { 0.878, 0.698, 0.353, 0.8 },
    title = { 0.941, 0.788, 0.471 }, titleSize = 12, range = true,
    iconCircle = { 0.133, 0.110, 0.173, 1 }, current = { 0.129, 0.102, 0.071, 0.95 }, accent = true,
    countPill = { 0.071, 0.059, 0.094, 1 }, countColor = { 0.941, 0.788, 0.471 },
    bar = { h = 6, round = true, color = { 0.878, 0.698, 0.353 }, bg = { 0.133, 0.110, 0.173, 1 } },
  },
  B = {
    name = "Classic WoW", desc = "Dark parchment, gold frame, quest-log look",
    font = "Fonts\\FRIZQT__.TTF", titleFont = "Fonts\\MORPHEUS.TTF",
    radius = 0, parchment = { 0.17, 0.12, 0.075, 0.95 }, frame = { 0.62, 0.48, 0.22, 1 },
    title = { 1, 0.82, 0 }, titleSize = 15, divider = { 0.45, 0.34, 0.15, 1 },
    checkLeft = true, noIcons = true, countInline = { 1, 0.82, 0 },
    text = { 0.94, 0.90, 0.82 }, sub = { 0.66, 0.59, 0.48 },
    bar = { h = 8, ticks = true, color = { 0.58, 0.37, 0.82 }, bg = { 0.05, 0.03, 0.02, 1 }, edge = { 0.42, 0.31, 0.13, 1 } },
  },
  C = {
    name = "Minimal glass", desc = "Light, see-through, big names and thin bars",
    font = "Fonts\\ARIALN.TTF",
    radius = 14, bg = { 0.03, 0.04, 0.06, 0.55 }, edge = { 1, 1, 1, 0.18 },
    title = { 1, 1, 1, 0.6 }, titleSize = 10, upper = true,
    noIcons = true, bigCurrent = true, countRight = { 1, 0.84, 0.42 }, progress = true,
    bar = { h = 2, color = { 1, 0.84, 0.42 }, bg = { 1, 1, 1, 0.12 } },
  },
}

function Sk.Key()
  local k = SousouPathDB and SousouPathDB.skin
  return Sk.LIST[k] and k or "A"
end
function Sk.Get() return Sk.LIST[Sk.Key()] end

function Sk.Set(key)
  if not Sk.LIST[key] then return false end
  SousouPathDB.skin = key
  if OFA.UI and OFA.UI.ApplySkin then OFA.UI.ApplySkin() end
  return true
end

-- font for the current style (nil = game font)
function Sk.Font(fs, size, flags, title)
  local s = Sk.Get()
  local file = (title and s.titleFont) or s.font or STANDARD_TEXT_FONT
  if file and fs.SetFont then
    local ok = fs:SetFont(file, size, flags or "")
    if ok == false and STANDARD_TEXT_FONT then fs:SetFont(STANDARD_TEXT_FONT, size, flags or "") end
  end
end

---------------------------------------------------------------- shape helpers
local function tex(parent, layer, sub)
  local t = parent:CreateTexture(nil, layer)
  if sub and t.SetDrawLayer then t:SetDrawLayer(layer, sub) end
  return t
end

local Set = {}
Set.__index = Set
function Set:Show() for _, t in ipairs(self.t) do t:Show() end end
function Set:Hide() for _, t in ipairs(self.t) do t:Hide() end end
function Set:Color(c)
  for _, t in ipairs(self.img) do t:SetVertexColor(c[1], c[2], c[3], c[4] or 1) end
  for _, t in ipairs(self.flat) do t:SetColorTexture(c[1], c[2], c[3], c[4] or 1) end
end

-- rounded filled rectangle (corners = quarters of a disc). top = true: only the top corners (header strip)
function Sk.Round(parent, layer, sub, top)
  local s = setmetatable({ t = {}, img = {}, flat = {} }, Set)
  local function corner(u1, u2, v1, v2)
    local t = tex(parent, layer, sub)
    t:SetTexture(M("disc"))
    t:SetTexCoord(u1, u2, v1, v2)
    s.t[#s.t + 1] = t; s.img[#s.img + 1] = t
    return t
  end
  local function flat()
    local t = tex(parent, layer, sub)
    t:SetColorTexture(1, 1, 1, 1)
    s.t[#s.t + 1] = t; s.flat[#s.flat + 1] = t
    return t
  end
  s.tl, s.tr = corner(0, 0.5, 0, 0.5), corner(0.5, 1, 0, 0.5)
  s.top, s.mid = flat(), flat()
  if not top then s.bl, s.br, s.bot = corner(0, 0.5, 0.5, 1), corner(0.5, 1, 0.5, 1), flat() end
  s.top = s.top
  function s:Layout(r, inset, height)
    inset = inset or 0
    for _, t in ipairs(self.t) do t:ClearAllPoints() end
    if r <= 0 then
      for _, t in ipairs({ self.tl, self.tr, self.top, self.bl, self.br, self.bot }) do if t then t:Hide() end end
      self.mid:Show()
      self.mid:SetPoint("TOPLEFT", inset, -inset)
      if height then self.mid:SetPoint("TOPRIGHT", -inset, -inset); self.mid:SetHeight(height)
      else self.mid:SetPoint("BOTTOMRIGHT", -inset, inset) end
      return
    end
    self.tl:SetSize(r, r); self.tl:SetPoint("TOPLEFT", inset, -inset)
    self.tr:SetSize(r, r); self.tr:SetPoint("TOPRIGHT", -inset, -inset)
    self.top:SetPoint("TOPLEFT", inset + r, -inset); self.top:SetPoint("TOPRIGHT", -inset - r, -inset); self.top:SetHeight(r)
    self.mid:SetPoint("TOPLEFT", inset, -inset - r)
    if self.bl then
      self.mid:SetPoint("BOTTOMRIGHT", -inset, inset + r)
      self.bl:SetSize(r, r); self.bl:SetPoint("BOTTOMLEFT", inset, inset)
      self.br:SetSize(r, r); self.br:SetPoint("BOTTOMRIGHT", -inset, inset)
      self.bot:SetPoint("BOTTOMLEFT", inset + r, inset); self.bot:SetPoint("BOTTOMRIGHT", -inset - r, inset); self.bot:SetHeight(r)
    else
      self.mid:SetPoint("TOPRIGHT", -inset, -inset - r)
      self.mid:SetHeight(math.max(1, (height or r * 2) - r))
    end
  end
  return s
end

-- rounded outline (corners = quarters of a thin ring, sides = 1 px lines)
function Sk.RoundLine(parent, layer, sub)
  local s = setmetatable({ t = {}, img = {}, flat = {} }, Set)
  local function corner(u1, u2, v1, v2)
    local t = tex(parent, layer, sub)
    t:SetTexture(M("roundline"))
    t:SetTexCoord(u1, u2, v1, v2)
    s.t[#s.t + 1] = t; s.img[#s.img + 1] = t
    return t
  end
  local function flat()
    local t = tex(parent, layer, sub)
    t:SetColorTexture(1, 1, 1, 1)
    s.t[#s.t + 1] = t; s.flat[#s.flat + 1] = t
    return t
  end
  s.tl, s.tr, s.bl, s.br = corner(0, 0.5, 0, 0.5), corner(0.5, 1, 0, 0.5), corner(0, 0.5, 0.5, 1), corner(0.5, 1, 0.5, 1)
  s.top, s.bot, s.lft, s.rgt = flat(), flat(), flat(), flat()
  function s:Layout(r)
    for _, t in ipairs(self.t) do t:ClearAllPoints() end
    local rr = math.max(r, 0)
    for _, c in ipairs({ { self.tl, "TOPLEFT" }, { self.tr, "TOPRIGHT" }, { self.bl, "BOTTOMLEFT" }, { self.br, "BOTTOMRIGHT" } }) do
      c[1]:SetSize(math.max(rr, 1), math.max(rr, 1)); c[1]:SetPoint(c[2], 0, 0)
      if rr <= 0 then c[1]:Hide() end
    end
    self.top:SetPoint("TOPLEFT", rr, 0); self.top:SetPoint("TOPRIGHT", -rr, 0); self.top:SetHeight(1)
    self.bot:SetPoint("BOTTOMLEFT", rr, 0); self.bot:SetPoint("BOTTOMRIGHT", -rr, 0); self.bot:SetHeight(1)
    self.lft:SetPoint("TOPLEFT", 0, -rr); self.lft:SetPoint("BOTTOMLEFT", 0, rr); self.lft:SetWidth(1)
    self.rgt:SetPoint("TOPRIGHT", 0, -rr); self.rgt:SetPoint("BOTTOMRIGHT", 0, rr); self.rgt:SetWidth(1)
  end
  return s
end

-- 9-slice of a square texture (size px, corner px), drawn "out" px outside the parent
function Sk.Slice(parent, layer, sub, file, size, corner, out)
  local s = setmetatable({ t = {}, img = {}, flat = {} }, Set)
  local c = corner / size
  local cuts = { { 0, c }, { c, 1 - c }, { 1 - c, 1 } }
  local pieces = {}
  for row = 1, 3 do
    for col = 1, 3 do
      local t = tex(parent, layer, sub)
      t:SetTexture(M(file))
      t:SetTexCoord(cuts[col][1], cuts[col][2], cuts[row][1], cuts[row][2])
      s.t[#s.t + 1] = t; s.img[#s.img + 1] = t
      pieces[(row - 1) * 3 + col] = t
    end
  end
  out = out or 0
  local k = corner
  local p = pieces
  p[1]:SetSize(k, k); p[1]:SetPoint("TOPLEFT", -out, out)
  p[3]:SetSize(k, k); p[3]:SetPoint("TOPRIGHT", out, out)
  p[7]:SetSize(k, k); p[7]:SetPoint("BOTTOMLEFT", -out, -out)
  p[9]:SetSize(k, k); p[9]:SetPoint("BOTTOMRIGHT", out, -out)
  p[2]:SetPoint("TOPLEFT", p[1], "TOPRIGHT"); p[2]:SetPoint("BOTTOMRIGHT", p[3], "BOTTOMLEFT")
  p[8]:SetPoint("TOPLEFT", p[7], "TOPRIGHT"); p[8]:SetPoint("BOTTOMRIGHT", p[9], "BOTTOMLEFT")
  p[4]:SetPoint("TOPLEFT", p[1], "BOTTOMLEFT"); p[4]:SetPoint("BOTTOMRIGHT", p[7], "TOPRIGHT")
  p[6]:SetPoint("TOPLEFT", p[3], "BOTTOMLEFT"); p[6]:SetPoint("BOTTOMRIGHT", p[9], "TOPRIGHT")
  p[5]:SetPoint("TOPLEFT", p[1], "BOTTOMRIGHT"); p[5]:SetPoint("BOTTOMRIGHT", p[9], "TOPLEFT")
  return s
end

-- pill (rounded bar): left cap, middle, right cap. :Place(anchorFrame, x, y, w, h)
function Sk.Pill(parent, layer, sub)
  local s = setmetatable({ t = {}, img = {}, flat = {} }, Set)
  s.l = tex(parent, layer, sub); s.l:SetTexture(M("disc")); s.l:SetTexCoord(0, 0.5, 0, 1)
  s.r = tex(parent, layer, sub); s.r:SetTexture(M("disc")); s.r:SetTexCoord(0.5, 1, 0, 1)
  s.m = tex(parent, layer, sub); s.m:SetColorTexture(1, 1, 1, 1)
  s.t = { s.l, s.m, s.r }; s.img = { s.l, s.r }; s.flat = { s.m }
  function s:Place(rel, point, x, y, w, h, round)
    local cap = (round == false) and 0 or math.floor(h / 2)
    for _, t in ipairs(self.t) do t:ClearAllPoints() end
    if cap <= 0 or w < h then
      self.l:Hide(); self.r:Hide(); self.m:Show()
      self.m:SetPoint("TOPLEFT", rel, point, x, y); self.m:SetSize(math.max(1, w), h)
      return
    end
    self.l:Show(); self.r:Show(); self.m:Show()
    self.l:SetSize(cap, h); self.l:SetPoint("TOPLEFT", rel, point, x, y)
    self.m:SetSize(math.max(1, w - 2 * cap), h); self.m:SetPoint("TOPLEFT", rel, point, x + cap, y)
    self.r:SetSize(cap, h); self.r:SetPoint("TOPLEFT", rel, point, x + w - cap, y)
  end
  return s
end

Sk.M = M
