local ADDON, OFA = ...
local Tr = OFA.T
local P = OFA.Pins
local T = {}
OFA.HintTip = T

local STATE_LABEL = OFA.TT({ todo = "To pick up", doing = "In progress", ready = "To turn in", done = "Completed" })
local STATE_COLOR = { done = { 0.6, 0.6, 0.6 }, todo = { 1.0, 0.82, 0.0 }, doing = { 0.4, 0.8, 1.0 }, ready = { 0.3, 0.9, 0.4 } }
local TONE = { npc = { 1.0, 0.82, 0.0 }, info = { 1, 1, 1 }, dim = { 0.65, 0.65, 0.65 } }
local cur

function T.Render()
  if not cur then return end
  local ctx = OFA.ctx
  if not ctx then return end
  local q, state = cur.q, cur.state
  GameTooltip:SetOwner(cur.owner, cur.anchor or "ANCHOR_LEFT")
  local ql = P.Level(q, ctx)
  local r, g, b = P.DiffColor(ql, ctx.level, ctx.greenRange)
  local sc = STATE_COLOR[state] or STATE_COLOR.todo
  GameTooltip:AddDoubleLine(P.Tag(q, ctx.level, ql) .. " " .. q.name, STATE_LABEL[state] or "", r, g, b, sc[1], sc[2], sc[3])
  -- notes on the quest: yours and the other players' (UI/Notes.lua)
  if OFA.Notes and q.id then
    for _, l in ipairs(OFA.Notes.TooltipLines(q.id)) do GameTooltip:AddLine(l[1], l[2][1], l[2][2], l[2][3], true) end
  end
  if IsShiftKeyDown and IsShiftKeyDown() then
    for _, l in ipairs(OFA.Hints.Lines(q, state, ctx)) do
      local c = TONE[l.tone] or TONE.info
      GameTooltip:AddLine(l.text, c[1], c[2], c[3], true)
    end
  else
    GameTooltip:AddLine(Tr("Hold Shift: where to go"), 0.6, 0.6, 0.6)
  end
  GameTooltip:Show()
end

function T.Show(owner, q, state, anchor)
  cur = { owner = owner, q = q, state = state, anchor = anchor }
  T.Render()
end

function T.Hide()
  cur = nil
  GameTooltip:Hide()
end

-- pressing or releasing Shift with the mouse over refreshes the hint right away
local ev = CreateFrame("Frame")
ev:RegisterEvent("MODIFIER_STATE_CHANGED")
ev:SetScript("OnEvent", function() if cur then T.Render() end end)
