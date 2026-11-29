local ADDON, OFA = ...
local styleSel
local K = OFA.UIKit
local B = {}
OFA.BlizzOptions = B

local GOLD = K.GOLD
local panel, registered
local toggles, zoneRows = {}, {}

local function build()
  panel = CreateFrame("Frame", "SousouPathOptionsPanel")
  panel.name = "SousouPath"

  local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", 16, -16)
  title:SetText("SousouPath")
  local sub = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
  sub:SetText("Leveling planner for WoW: Forever. The same settings are in the window (/sp).")

  -- general options
  K.text(panel, 10, 16, -62, 200, "LEFT", GOLD):SetText("OPTIONS")
  local DB = function() return SousouPathDB end
  local specs = {
    { "Include elite quests", "They need a group.",
      function() return DB().allowElite end, function(v) DB().allowElite = v; OFA.Recompute() end },
    { "Blizzard waypoint on the step", "Marker on map and tracker.",
      function() return DB().waypoint end, function(v) DB().waypoint = v; OFA.Recompute() end },
    { "On-screen arrow", "With the distance to the next step.",
      function() return DB().arrow end, function(v) DB().arrow = v; OFA.Recompute() end },
    { "Show the \"Next step\" box", "The compact HUD.",
      function() return DB().shown ~= false end, function(v) if v then OFA.UI.Show() else OFA.UI.Hide() end end },
    { "Lock box and arrow position", "No dragging.",
      function() return DB().locked end, function(v) DB().locked = v end },
    { "Dungeon quests", "Inside the route (group needed).",
      function() return DB().dungeons ~= false end, function(v) DB().dungeons = v; OFA.Recompute() end },
    { "Minimap button", "Shift + right-click: opens the route.",
      function() return not DB().minimap.hide end, function(v) OFA.Minimap.SetShown(v) end },
    { "Markers on NPCs and mobs", "Star over the step NPC, skull over its mobs.",
      function() return DB().marks ~= false end, function(v) OFA.Marks.Toggle(v) end },
  }
  for i, sp in ipairs(specs) do
    toggles[i] = K.toggleRow(panel, -80 - (i - 1) * 40, sp[1], sp[2], sp[3], sp[4], 38, 270)
    toggles[i]:SetPoint("TOPLEFT", 10, -80 - (i - 1) * 40)
  end

  -- zones: chosen in the window (there are many)
  K.text(panel, 10, 310, -62, 200, "LEFT", GOLD):SetText("ZONES")
  local bz = K.button(panel, "Choose zones...", 240, 24, function() OFA.Window.Toggle("zones") end)
  bz:SetPoint("TOPLEFT", 304, -80)
  local bz2 = K.button(panel, "Use the recommended zones", 240, 24, function()
    local raceID = OFA.RaceID()
    SousouPathDB.zones = OFA.ZonePicker.Path(raceID, OFA.PlayerFaction, UnitLevel("player"))
    OFA.Recompute()
  end)
  bz2:SetPoint("TOPLEFT", 304, -110)

  -- quest pins (right column, below the zones)
  K.text(panel, 10, 310, -172, 200, "LEFT", GOLD):SetText("MAP")
  local pinSpecs = {
    { "Quests on the map", "map" },
    { "Quests on the minimap", "minimap" },
  }
  for i, sp in ipairs(pinSpecs) do
    local key = sp[2]
    local row = K.toggleRow(panel, -190 - (i - 1) * 34, sp[1], "",
      function() return SousouPathDB.pins[key] end,
      function(v) SousouPathDB.pins[key] = v; OFA.MapPins.Refresh() end, 30, 250)
    row:SetPoint("TOPLEFT", 304, -190 - (i - 1) * 34)
    zoneRows[#zoneRows + 1] = row
  end

  -- box style
  styleSel = K.styleSelector(panel, 304, -270, 78)

  -- actions
  local b1 = K.button(panel, "Open the SousouPath window", 240, 24, function() OFA.Window.Toggle("route") end)
  b1:SetPoint("TOPLEFT", 16, -388)
  local b2 = K.button(panel, "Run the setup wizard again", 240, 24, function() OFA.Wizard.Open() end)
  b2:SetPoint("TOPLEFT", 16, -418)
  local b3 = K.button(panel, "Restore ignored quests and dungeons", 240, 24, function()
    SousouPathDB.ignored = {}
    SousouPathDB.ignoredDungeons = {}
    OFA.Recompute()
  end)
  b3:SetPoint("TOPLEFT", 16, -448)

  panel:SetScript("OnShow", function() B.Refresh() end)
  panel.OnCommit = function() end
  panel.OnDefault = function() end
  panel.OnRefresh = function() B.Refresh() end
  return panel
end

function B.Refresh()
  if not SousouPathDB then return end
  for _, t in ipairs(toggles) do t.refresh() end
  for _, r in ipairs(zoneRows) do r.refresh() end
  if styleSel then styleSel.refresh() end
end

function B.Register()
  if registered then return end
  registered = true
  build()
  pcall(function()
    if Settings and Settings.RegisterCanvasLayoutCategory then
      local cat = Settings.RegisterCanvasLayoutCategory(panel, panel.name)
      Settings.RegisterAddOnCategory(cat)
      B.category = cat
    elseif InterfaceOptions_AddCategory then
      InterfaceOptions_AddCategory(panel)
    end
  end)
end

-- opens the panel in the game menu (Options > AddOns > SousouPath)
function B.Open()
  if not registered then B.Register() end
  local ok = pcall(function()
    if Settings and Settings.OpenToCategory and B.category then
      if B.category.GetID then Settings.OpenToCategory(B.category:GetID()) else Settings.OpenToCategory(panel.name) end
    elseif InterfaceOptionsFrame_OpenToCategory then
      InterfaceOptionsFrame_OpenToCategory(panel)
      InterfaceOptionsFrame_OpenToCategory(panel)   -- known client bug: needs to be called twice
    else
      error("no menu API")
    end
  end)
  if not ok then OFA.Say("open the game menu > Options > AddOns > SousouPath") end
end
