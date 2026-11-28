local ADDON, OFA = ...
-- Palette inspired by "night" guides: night blue, light text, gold accents. RGB values 0..1.
local T = {
  bg = { 0.075, 0.094, 0.145, 0.94 }, head = { 0.133, 0.145, 0.204, 1 }, edge = { 0.22, 0.235, 0.31, 1 },
  sep = { 1, 1, 1, 0.07 }, hover = { 1, 1, 1, 0.05 },
  text = { 0.97, 0.97, 0.99 }, dim = { 0.76, 0.79, 0.86 }, dim2 = { 0.57, 0.63, 0.73 },
  gold = { 0.90, 0.73, 0.40 }, npc = { 0.58, 0.79, 1.0 }, item = { 0.78, 0.68, 1.0 }, green = { 0.42, 0.85, 0.60 },
  nearBg = { 0.90, 0.73, 0.40, 0.10 }, barBg = { 0.15, 0.155, 0.195, 1 },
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
