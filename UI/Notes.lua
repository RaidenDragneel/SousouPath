local ADDON, OFA = ...
-- Notes on a quest: a line you write for yourself and for the other players ("the giver walks around the
-- camp", "loot the crates behind the tent"). Saved with your quest facts (Core/Recorder.lua) and shared with
-- them (Core/Sync.lua, Share data); the other players' notes come back the same way (Core/Community.lua) and
-- show in the quest tooltip. One line, no colors or links (Community.CleanNote).
local N = {}
OFA.Notes = N
local Tr = OFA.T

local f

local function K() return OFA.UIKit end

local function build()
  local UK = K()
  f = CreateFrame("Frame", "SousouPathNote", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  f:SetSize(420, 250)
  f:SetPoint("CENTER", 0, 60)
  f:SetFrameStrata("DIALOG")
  f:SetClampedToScreen(true)
  f:EnableMouse(true)
  f:SetMovable(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)
  if f.SetBackdrop then
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    f:SetBackdropColor(0.063, 0.051, 0.090, 0.97)
    f:SetBackdropBorderColor(0.420, 0.322, 0.149, 1)
  end
  if UISpecialFrames then table.insert(UISpecialFrames, "SousouPathNote") end
  OFA.Theme.OuterFrame(f)
  f.deco = OFA.Theme.Corners(f, 36, 4)
  -- a gold stripe on the left, like the rows of the route
  local stripe = UK.solid(f, "ARTWORK", { UK.GOLD[1], UK.GOLD[2], UK.GOLD[3], 1 })
  stripe:SetPoint("TOPLEFT", 1, -1)
  stripe:SetPoint("BOTTOMLEFT", 1, 1)
  stripe:SetWidth(3)

  local cap = UK.text(f, 9, 18, -14, 300, "LEFT", UK.GOLD)
  cap:SetText(Tr("QUEST NOTE"))
  f.title = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  OFA.Theme.Title(f.title, 14)
  f.title:SetTextColor(0.941, 0.788, 0.471)
  f.title:SetPoint("TOPLEFT", 18, -28)
  f.title:SetWidth(350)
  f.title:SetJustifyH("LEFT")
  if f.title.SetWordWrap then f.title:SetWordWrap(false) end
  local x = UK.button(f, "x", 22, 20, function() f:Hide() end)
  x:SetPoint("TOPRIGHT", -28, -12)

  local box = CreateFrame("Frame", nil, f)
  box:SetPoint("TOPLEFT", 16, -56)
  box:SetPoint("TOPRIGHT", -16, -56)
  box:SetHeight(26)
  local bg = UK.solid(box, "BACKGROUND", { 0.071, 0.059, 0.094, 1 })
  bg:SetAllPoints()
  UK.frameBorder(box, { 0.878, 0.698, 0.353, 0.55 })
  local e = CreateFrame("EditBox", nil, box)
  e:SetPoint("TOPLEFT", 8, -3)
  e:SetPoint("BOTTOMRIGHT", -8, 3)
  e:SetAutoFocus(false)
  e:SetFontObject(GameFontHighlight)
  if e.SetMaxBytes then e:SetMaxBytes(OFA.Community.MAX_NOTE + 1) end
  e:SetScript("OnEscapePressed", function() f:Hide() end)
  e:SetScript("OnEnterPressed", function() N.Save() end)
  e:SetScript("OnTextChanged", function(self)
    f.count:SetText(string.format("%d / %d", #(self:GetText() or ""), OFA.Community.MAX_NOTE))
  end)
  f.edit = e
  f.count = UK.text(f, 9, 0, -86, 80, "RIGHT", { 0.5, 0.5, 0.55 })
  f.count:ClearAllPoints()
  f.count:SetPoint("TOPRIGHT", -18, -86)
  local info = UK.text(f, 9, 18, -86, 300, "LEFT", { 0.5, 0.5, 0.55 })
  info:SetText(Tr("Shared with the other players together with your quest data."))

  local cap2 = UK.text(f, 9, 18, -110, 300, "LEFT", UK.GOLD)
  cap2:SetText(Tr("OTHER PLAYERS"))
  f.others = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  f.others:SetPoint("TOPLEFT", 18, -126)
  f.others:SetWidth(384)
  f.others:SetJustifyH("LEFT")
  f.others:SetJustifyV("TOP")
  f.others:SetHeight(76)
  f.others:SetTextColor(0.80, 0.82, 0.88)

  local cancel = UK.button(f, Tr("Cancel"), 90, 24, function() f:Hide() end)
  cancel:SetPoint("BOTTOMRIGHT", -14, 14)
  local save = UK.button(f, Tr("Save"), 90, 24, function() N.Save() end)
  save:SetPoint("RIGHT", cancel, "LEFT", -8, 0)
  save.label:SetTextColor(UK.GOLD[1], UK.GOLD[2], UK.GOLD[3])
  f.del = UK.button(f, Tr("Delete"), 90, 24, function() f.edit:SetText(""); N.Save() end)
  f.del:SetPoint("BOTTOMLEFT", 14, 14)
end

function N.Open(q)
  if not (q and q.id and OFA.Community) then return end
  if not f then build() end
  f.qid = q.id
  f.title:SetText(q.name or ("#" .. q.id))
  local mine, others = OFA.Community.Notes(q.id)
  f.edit:SetText(mine or "")
  if mine then f.del:Show() else f.del:Hide() end
  if #others > 0 then
    local lines = {}
    for _, t in ipairs(others) do lines[#lines + 1] = "|cffd9ad40-|r " .. t end
    f.others:SetText(table.concat(lines, "\n"))
  else
    f.others:SetText("|cff808080" .. Tr("No notes from other players yet.") .. "|r")
  end
  f:Show()
  f.edit:SetFocus()
  f.edit:HighlightText()
end

function N.Save()
  if not (f and f.qid) then return end
  OFA.Recorder.SetNote(f.qid, f.edit:GetText())
  f:Hide()
  if OFA.Window and OFA.Window.Refresh then OFA.Window.Refresh() end
end

-- the lines for a tooltip (yours first)
function N.TooltipLines(qid)
  if not OFA.Community then return {} end
  local mine, others = OFA.Community.Notes(qid)
  local out = {}
  if mine then out[#out + 1] = { Tr("Your note: ") .. mine, OFA.UIKit.GOLD } end
  for i, t in ipairs(others) do
    if i > 3 then break end
    out[#out + 1] = { "\194\183 " .. t, { 0.78, 0.80, 0.86 } }
  end
  return out
end
