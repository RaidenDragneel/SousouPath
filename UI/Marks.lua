local ADDON, OFA = ...
-- Markers above the NPCs and mobs of the step you are on: a star over the NPC to talk to (quest giver, turn-in,
-- innkeeper, flight master, vendor) and a skull over the mobs to kill. They sit on the nameplates, so they show
-- when you are near (the game draws nameplates only close by). An NPC is marked only near the coordinates the
-- route has for it, so a namesake elsewhere is not. Friendly NPCs have no nameplate by default: while you are near
-- the NPC of the step (and out of combat) the friendly NPC nameplates are turned on, then put back as they were.
-- /sp marks off turns all this off.
local M = {}
OFA.Marks = M

local STAR = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_1"
local SKULL = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8"
local NPC_NEAR = 60        -- yards: you are near the NPC of the step (its nameplate is turned on)
local NPC_AT = 120         -- yards: a nameplate with that name is the one of the step only within this

local npcs, mobs = {}, {}  -- npcs: { [name] = { z, x, y } }, mobs: { [name] = true }
local frame
local cvarSet, cvarOld = false, nil

local function enabled() return not (SousouPathDB and SousouPathDB.marks == false) end

local function inCombat() return InCombatLockdown and InCombatLockdown() end

local function friendlyPlates(on)
  if not (GetCVar and SetCVar) or inCombat() then return end
  if on and not cvarSet then
    cvarOld = GetCVar("nameplateShowFriendlyNPCs")
    if cvarOld ~= "1" then
      pcall(SetCVar, "nameplateShowFriendlyNPCs", "1")
      SousouPathDB.platesOld = cvarOld            -- kept across /reload, to put it back
    end
    cvarSet = true
  elseif not on and cvarSet then
    if cvarOld and cvarOld ~= "1" then pcall(SetCVar, "nameplateShowFriendlyNPCs", cvarOld) end
    SousouPathDB.platesOld = nil
    cvarSet, cvarOld = false, nil
  end
end

-- The game can hide from addons the names of the units on nameplates ("secret" values: they cannot be read or
-- compared, e.g. in combat). Then that nameplate simply gets no marker: no error, the next one is checked again.
local function secret(v) return issecretvalue and issecretvalue(v) end

local function markOf(unit)
  local name = UnitName and UnitName(unit)
  if not name then return nil end
  if secret(name) then return nil end
  if mobs[name] and UnitCanAttack and UnitCanAttack("player", unit) then return SKULL end
  local at = npcs[name]
  if at then
    local pos = OFA.GetPlayerPos and OFA.GetPlayerPos()
    if not pos or pos.z ~= at.z or OFA.Router.dist(pos, at) <= NPC_AT then return STAR end
  end
  return nil
end

local function apply(unit)
  local plate = C_NamePlate and C_NamePlate.GetNamePlateForUnit and C_NamePlate.GetNamePlateForUnit(unit)
  if not plate then return end
  local tex
  if enabled() then
    local ok, t = pcall(markOf, unit)                  -- any other value the game hides: no marker on this one
    if ok then tex = t end
  end
  if not tex then
    if plate.sousouMark then plate.sousouMark:Hide() end
    return
  end
  if not plate.sousouMark then
    local f = CreateFrame("Frame", nil, plate)
    f:SetSize(22, 22)
    f:SetPoint("BOTTOM", plate, "TOP", 0, 4)
    f.icon = f:CreateTexture(nil, "OVERLAY")
    f.icon:SetAllPoints()
    plate.sousouMark = f
  end
  plate.sousouMark.icon:SetTexture(tex)
  plate.sousouMark:Show()
end

local function refreshAll()
  if not (C_NamePlate and C_NamePlate.GetNamePlates) then return end
  for _, plate in ipairs(C_NamePlate.GetNamePlates() or {}) do
    local unit = plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit)
    if unit then apply(unit) end
  end
end

-- the box calls this with what the stop shown needs: npcs = { [name] = {z,x,y} }, mobs = { [name] = true }
function M.Set(newNpcs, newMobs)
  npcs, mobs = newNpcs or {}, newMobs or {}
  if not frame then M.Create() end
  M.Update()
  refreshAll()
end

-- once per second (with the box): friendly NPC nameplates on only near the NPC of the step
function M.Update()
  if not enabled() then friendlyPlates(false); return end
  local pos = OFA.GetPlayerPos and OFA.GetPlayerPos()
  local near = false
  if pos then
    for _, at in pairs(npcs) do
      if at.z == pos.z and OFA.Router.dist(pos, at) <= NPC_NEAR then near = true; break end
    end
  end
  friendlyPlates(near)
end

function M.Create()
  if frame or not CreateFrame then return end
  frame = CreateFrame("Frame")
  -- a /reload while they were on: put the user's setting back (they come back on if you are still near)
  if SousouPathDB and SousouPathDB.platesOld and SetCVar and not inCombat() then
    pcall(SetCVar, "nameplateShowFriendlyNPCs", SousouPathDB.platesOld)
    SousouPathDB.platesOld = nil
  end
  frame:RegisterEvent("NAME_PLATE_UNIT_ADDED")
  frame:RegisterEvent("NAME_PLATE_UNIT_REMOVED")
  frame:RegisterEvent("PLAYER_REGEN_ENABLED")
  frame:RegisterEvent("PLAYER_LOGOUT")
  frame:SetScript("OnEvent", function(_, event, unit)
    if event == "NAME_PLATE_UNIT_ADDED" then apply(unit)
    elseif event == "NAME_PLATE_UNIT_REMOVED" then
      local plate = C_NamePlate and C_NamePlate.GetNamePlateForUnit and C_NamePlate.GetNamePlateForUnit(unit)
      if plate and plate.sousouMark then plate.sousouMark:Hide() end
    elseif event == "PLAYER_REGEN_ENABLED" then M.Update()
    elseif event == "PLAYER_LOGOUT" then friendlyPlates(false)      -- never leave the user's setting changed
    end
  end)
end

function M.Toggle(on)
  SousouPathDB.marks = on and true or false
  if not on then friendlyPlates(false) end
  refreshAll()
end
