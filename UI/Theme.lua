local ADDON, OFA = ...
-- Palette "Grimoire" (the same as the Fuck!I forget addon): obsidian with a hint of violet, burnished gold,
-- warm light text. RGB values 0..1.
local T = {
  bg = { 0.063, 0.051, 0.090, 0.94 }, head = { 0.090, 0.075, 0.122, 1 }, edge = { 0.173, 0.149, 0.220, 1 },
  sep = { 1, 1, 1, 0.07 }, hover = { 1, 1, 1, 0.05 },
  text = { 0.937, 0.906, 0.839 }, dim = { 0.71, 0.68, 0.76 }, dim2 = { 0.553, 0.522, 0.608 },
  gold = { 0.878, 0.698, 0.353 }, npc = { 0.58, 0.79, 1.0 }, item = { 0.78, 0.68, 1.0 }, green = { 0.435, 0.816, 0.541 },
  nearBg = { 0.878, 0.698, 0.353, 0.10 }, barBg = { 0.133, 0.110, 0.173, 1 },
  goldText = { 0.941, 0.788, 0.471 }, goldDim = { 0.420, 0.322, 0.149, 1 }, goldDeep = { 0.239, 0.184, 0.090, 1 },
  goldBg = { 0.129, 0.102, 0.071, 1 }, ink = { 0.102, 0.071, 0.031 }, frameOut = { 0.043, 0.035, 0.063, 1 },
}
T.hex = function(c) return string.format("|cff%02x%02x%02x", c[1] * 255, c[2] * 255, c[3] * 255) end
T.NPC, T.ITEM, T.DIM, T.GOLD, T.GREEN, T.TEXT, T.OFF = T.hex(T.npc), T.hex(T.item), T.hex(T.dim), T.hex(T.gold), T.hex(T.green), T.hex(T.text), "|r"
T.MEDIA = "Interface\\AddOns\\" .. ADDON .. "\\Media\\"
T.ICON = { pin = 1, npc = 2, pickup = 3, turnin = 4, kill = 5, item = 6, check = 7, chevron = 8 }
OFA.Theme = T

-- monochrome icon from the atlas (Media/icons.tga, 8 icons 32x32)
function T.SetIcon(tex, name, color)
  local i = T.ICON[name] or 1
  tex:SetTexture(T.MEDIA .. "icons")
  tex:SetTexCoord((i - 1) / 8, i / 8, 0, 1)
  local c = color or T.dim
  tex:SetVertexColor(c[1], c[2], c[3], 1)
end

function T.Font(fs, size, flags)
  if STANDARD_TEXT_FONT then fs:SetFont(STANDARD_TEXT_FONT, size, flags or "") end
end

-- titles in Cinzel (Media/fonts), the game font if the file cannot be used
T.FONT_TITLE = T.MEDIA .. "fonts\\Cinzel-Bold.ttf"
function T.Title(fs, size)
  local ok = fs.SetFont and fs:SetFont(T.FONT_TITLE, size, "")
  if ok == false and STANDARD_TEXT_FONT then fs:SetFont(STANDARD_TEXT_FONT, size, "") end
end
-- WoW loads a font file the first time a string uses it, and a string filled in that moment can stay blank:
-- load Cinzel as soon as the addon loads
if CreateFrame and UIParent then
  local pre = CreateFrame("Frame", nil, UIParent)
  pre:SetSize(1, 1); pre:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -100, 100); pre:SetAlpha(0)
  local fs = pre:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  T.Title(fs, 12); fs:SetPoint("TOPLEFT"); fs:SetText("SousouPath 0123456789")
end

-- gold filigree on the four corners of a frame, above its content; and a second thin gold frame outside it
function T.Corners(f, size, inset)
  local deco = CreateFrame("Frame", nil, f)
  deco:SetAllPoints()
  deco:SetFrameLevel((tonumber(f:GetFrameLevel()) or 1) + 30)
  size, inset = size or 48, inset or 5
  local spec = { { "TOPLEFT", 0, 1, 0, 1, inset, -inset }, { "TOPRIGHT", 1, 0, 0, 1, -inset, -inset },
    { "BOTTOMLEFT", 0, 1, 1, 0, inset, inset }, { "BOTTOMRIGHT", 1, 0, 1, 0, -inset, inset } }
  for _, sp in ipairs(spec) do
    local t = deco:CreateTexture(nil, "OVERLAY")
    t:SetTexture(T.MEDIA .. "corner")
    t:SetTexCoord(sp[2], sp[3], sp[4], sp[5])
    t:SetSize(size, size)
    t:SetPoint(sp[1], sp[6], sp[7])
    t:SetVertexColor(0.79, 0.59, 0.25, 1)
  end
  if deco.EnableMouse then deco:EnableMouse(false) end
  return deco
end
function T.OuterFrame(f)
  local function line(c, d)
    for _, e in ipairs({ { "TOPLEFT", "TOPRIGHT", -d, d, d, d, nil, 1 }, { "BOTTOMLEFT", "BOTTOMRIGHT", -d, -d, d, -d, nil, 1 },
      { "TOPLEFT", "BOTTOMLEFT", -d, d, -d, -d, 1, nil }, { "TOPRIGHT", "BOTTOMRIGHT", d, d, d, -d, 1, nil } }) do
      local t = f:CreateTexture(nil, "BACKGROUND", nil, -7)
      t:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
      t:SetPoint(e[1], e[3], e[4]); t:SetPoint(e[2], e[5], e[6])
      if e[7] then t:SetWidth(e[7]) end
      if e[8] then t:SetHeight(e[8]) end
    end
  end
  line(T.frameOut, 2); line(T.frameOut, 3); line(T.goldDeep, 4)
  local sh = f:CreateTexture(nil, "BACKGROUND", nil, -8)
  sh:SetTexture(T.MEDIA .. "shadow")
  sh:SetPoint("TOPLEFT", -16, 16); sh:SetPoint("BOTTOMRIGHT", 16, -16)
  sh:SetVertexColor(0, 0, 0, 0.6)
end
