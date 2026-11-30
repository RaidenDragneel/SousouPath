local ADDON, OFA = ...
local Tr = OFA.T
-- Quest item button next to the box: when the step you are on needs an item to be USED (a net, a swatter, a
-- totem...), click it here instead of opening your bags.
-- WoW rules: a button that uses items is a protected (secure) frame. It cannot be shown, hidden, moved or changed
-- during combat, and anything it is anchored to becomes protected too. So it is NOT a child of the box: it sits on
-- UIParent next to the box, and it is updated only out of combat (changes asked in combat wait for its end).
local UB = {}
OFA.UseItem = UB

local SIZE = 36
local btn, wanted, current
local pendingAfterCombat = false

local function inCombat() return InCombatLockdown and InCombatLockdown() end

local function itemCount(id)
  if C_Item and C_Item.GetItemCount then return C_Item.GetItemCount(id) or 0 end
  return (GetItemCount and GetItemCount(id)) or 0
end

local function hasUse(id)
  local spell
  if C_Item and C_Item.GetItemSpell then spell = C_Item.GetItemSpell(id)
  elseif GetItemSpell then spell = GetItemSpell(id) end
  return spell ~= nil
end

local function itemIcon(id)
  if C_Item and C_Item.GetItemIconByID then return C_Item.GetItemIconByID(id) end
  return GetItemIcon and GetItemIcon(id) or nil
end

-- the item to offer for a quest: one it gives or needs, that you have and that has a Use: effect
function UB.ItemFor(qid)
  local list = OFA.Data.useItems and OFA.Data.useItems[qid]
  for _, id in ipairs(list or {}) do
    if itemCount(id) > 0 and hasUse(id) then return id end
  end
  return nil
end

-- chooses the item: the quests of the stop shown first (objectives still to do), then your other quests in
-- route order. Returns itemID, questID.
function UB.Pick(stop, plan, ctx)
  local seen = {}
  local function try(qid)
    if not qid or seen[qid] then return nil end
    seen[qid] = true
    local a = ctx.active[qid]
    if not a or a.complete then return nil end
    return UB.ItemFor(qid)
  end
  local first = stop and stop.items and stop.items[1]
  if first and first.kind == "hearth" and not first.done and itemCount(6948) > 0 then return 6948, nil end
  for _, it in ipairs((stop and stop.items) or {}) do
    -- a quest started by an item you just looted: the button uses it (it opens the quest)
    local q = it.kind == "pickup" and it.q and OFA.Data.quests[it.q]
    if q and q.s and q.s.drop and q.s.item and not ctx.active[it.q] and itemCount(q.s.item) > 0 then return q.s.item, it.q end
    local id = it.kind ~= "abandon" and try(it.q)
    if id then return id, it.q end
  end
  for _, s in ipairs((plan and plan.steps) or {}) do
    local id = try(s.q)
    if id then return id, s.q end
  end
  return nil
end

local function create()
  if btn or not CreateFrame then return end
  btn = CreateFrame("Button", "SousouPathUseItem", UIParent, "SecureActionButtonTemplate")
  btn:SetSize(SIZE, SIZE)
  btn:SetFrameStrata("MEDIUM")
  btn:RegisterForClicks("AnyUp", "AnyDown")
  btn:SetAttribute("type", "item")
  btn.bg = btn:CreateTexture(nil, "BACKGROUND")
  btn.bg:SetAllPoints()
  btn.bg:SetColorTexture(0.04, 0.05, 0.09, 0.9)
  btn.icon = btn:CreateTexture(nil, "ARTWORK")
  btn.icon:SetPoint("TOPLEFT", 2, -2)
  btn.icon:SetPoint("BOTTOMRIGHT", -2, 2)
  btn.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  btn.edge = btn:CreateTexture(nil, "BORDER")
  btn.edge:SetAllPoints()
  btn.edge:SetColorTexture(0.85, 0.68, 0.25, 1)
  btn.count = btn:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
  btn.count:SetPoint("BOTTOMRIGHT", -2, 2)
  local ok, cd = pcall(CreateFrame, Tr("Cooldown"), nil, btn, "CooldownFrameTemplate")
  if ok and cd then cd:SetAllPoints(btn.icon); btn.cd = cd end
  btn:SetScript("OnEnter", function(self)
    if not current then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    if GameTooltip.SetItemByID then GameTooltip:SetItemByID(current.item) end
    local q = OFA.Data.quests[current.q]
    if q then GameTooltip:AddLine(Tr("For: ") .. q.name, 0.85, 0.68, 0.25) end
    GameTooltip:Show()
  end)
  btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
  btn:Hide()
  -- combat ended: apply what was asked meanwhile
  local ev = CreateFrame("Frame")
  ev:RegisterEvent("PLAYER_REGEN_ENABLED")
  ev:RegisterEvent("BAG_UPDATE_COOLDOWN")
  ev:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_ENABLED" then
      if pendingAfterCombat then pendingAfterCombat = false; UB.Apply() end
    else
      UB.Cooldown()
    end
  end)
  UB.frame = btn
end

-- cooldown and count: not protected, fine at any time
function UB.Cooldown()
  if not (btn and current) then return end
  btn.count:SetText(itemCount(current.item) > 1 and tostring(itemCount(current.item)) or "")
  if btn.cd then
    local start, dur, enable
    if C_Container and C_Container.GetItemCooldown then start, dur, enable = C_Container.GetItemCooldown(current.item)
    elseif GetItemCooldown then start, dur, enable = GetItemCooldown(current.item) end
    if start and dur and dur > 0 and enable ~= 0 then btn.cd:SetCooldown(start, dur) else btn.cd:Clear() end
  end
end

-- applies `wanted` (item, quest and box position) to the secure button; out of combat only
function UB.Apply()
  if not btn then return end
  if inCombat() then pendingAfterCombat = true; return end
  local box = _G.SousouPathFrame
  if not (wanted and box and box:IsShown()) then
    current = nil
    btn:Hide()
    return
  end
  if not current or current.item ~= wanted.item then btn:SetAttribute("item", "item:" .. wanted.item) end
  current = wanted
  btn.icon:SetTexture(itemIcon(wanted.item) or "Interface\\Icons\\INV_Misc_QuestionMark")
  -- next to the box's top left corner, in screen coordinates (no anchor to the box: see the top of the file)
  local left, top = box:GetLeft(), box:GetTop()
  btn:ClearAllPoints()
  if type(left) == "number" and type(top) == "number" then
    btn:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", left - 6, top - 2)
  else
    btn:SetPoint("CENTER", UIParent, "CENTER", -200, 120)
  end
  btn:Show()
  UB.Cooldown()
end

-- called by the box after every refresh
function UB.Update(stop, plan, ctx)
  create()
  if not btn then return end
  local item, q
  if SousouPathDB and SousouPathDB.useItem ~= false and stop and plan and ctx then item, q = UB.Pick(stop, plan, ctx) end
  local new = item and { item = item, q = q } or nil
  local same = (new and wanted and new.item == wanted.item and new.q == wanted.q) or (not new and not wanted)
  wanted = new
  if same and (not wanted or btn:IsShown()) then UB.Cooldown(); return end
  UB.Apply()
end

-- the box was moved: move the button with it (out of combat)
function UB.Follow() UB.Apply() end
