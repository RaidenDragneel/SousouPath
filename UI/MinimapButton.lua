local ADDON, OFA = ...
local Tr = OFA.T
local K = OFA.UIKit
local M = {}
OFA.Minimap = M

local GOLD = K.GOLD
local btn

local function place()
  if not btn then return end
  local cfg = SousouPathDB and SousouPathDB.minimap or { angle = 215 }
  local w = Minimap:GetWidth()
  if type(w) ~= "number" then w = 140 end
  local r = w / 2 + 5
  local rad = math.rad(cfg.angle or 215)
  btn:ClearAllPoints()
  btn:SetPoint("CENTER", Minimap, "CENTER", math.cos(rad) * r, math.sin(rad) * r)
end

local function onDragUpdate()
  local mx, my = Minimap:GetCenter()
  local px, py = GetCursorPosition()
  local s = Minimap:GetEffectiveScale()
  if type(mx) ~= "number" or type(px) ~= "number" or type(s) ~= "number" or s == 0 then return end
  px, py = px / s, py / s
  SousouPathDB.minimap.angle = math.deg(math.atan2(py - my, px - mx))
  place()
end

local function tooltip(self)
  GameTooltip:SetOwner(self, "ANCHOR_LEFT")
  GameTooltip:AddLine("SousouPath", GOLD[1], GOLD[2], GOLD[3])
  local s = OFA.plan and OFA.plan.steps[1]
  if s and OFA.UI then
    local main = OFA.UI.StepText(s)
    GameTooltip:AddLine(main, 1, 1, 1)
  end
  GameTooltip:AddLine(" ")
  GameTooltip:AddLine(Tr("Left-click: show/hide box and arrow"), 0.8, 0.8, 0.8)
  GameTooltip:AddLine(Tr("Right-click: options"), 0.8, 0.8, 0.8)
  GameTooltip:AddLine(Tr("Shift + right-click: open the route"), 1, 0.85, 0.4)
  GameTooltip:AddLine(Tr("Drag: move the button"), 0.6, 0.6, 0.6)
  GameTooltip:Show()
end

function M.Create()
  if btn then return btn end
  btn = CreateFrame("Button", "SousouPathMinimapButton", Minimap)
  btn:SetSize(31, 31)
  btn:SetFrameStrata("MEDIUM")
  btn:SetFrameLevel(8)
  btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  btn:RegisterForDrag("LeftButton")

  local border = btn:CreateTexture(nil, "OVERLAY")
  border:SetSize(53, 53)
  border:SetPoint("TOPLEFT")
  border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

  local back = btn:CreateTexture(nil, "BACKGROUND")
  back:SetSize(22, 22)
  back:SetPoint("CENTER", 0, 1)
  back:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
  K.circle(back, btn)
  local inner = btn:CreateTexture(nil, "ARTWORK")
  inner:SetSize(19, 19)
  inner:SetPoint("CENTER", 0, 1)
  inner:SetColorTexture(0.063, 0.051, 0.090, 1)
  K.circle(inner, btn)
  local letter = btn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  letter:SetPoint("CENTER", 0, 1)
  letter:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
  letter:SetText("S")
  btn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

  btn:SetScript("OnClick", function(_, button)
    if button == "RightButton" then
      if IsShiftKeyDown() then OFA.Window.Toggle("route") else OFA.Window.Toggle("options") end
    else
      OFA.UI.Toggle()
    end
  end)
  btn:SetScript("OnEnter", tooltip)
  btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
  btn:SetScript("OnDragStart", function(self)
    self:SetScript("OnUpdate", onDragUpdate)
    GameTooltip:Hide()
  end)
  btn:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)

  place()
  M.Apply()
  return btn
end

function M.Apply()
  if not btn then return end
  if SousouPathDB and SousouPathDB.minimap and SousouPathDB.minimap.hide then btn:Hide() else btn:Show() end
end

function M.SetShown(v)
  SousouPathDB.minimap.hide = not v
  M.Apply()
end
