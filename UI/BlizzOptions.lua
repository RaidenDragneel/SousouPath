local ADDON, OFA = ...
local Tr = OFA.T
local styleSel, langSel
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
  sub:SetText(Tr("Leveling planner for WoW: Forever. The same settings are in the window (/sp)."))

  -- general options
  K.text(panel, 10, 16, -62, 200, "LEFT", GOLD):SetText(Tr("OPTIONS"))
  local DB = function() return SousouPathDB end
  local specs = {
    { Tr("Group elite quests"), Tr("Off: only elites you outlevel by 4."),
      function() return DB().allowElite end, function(v) DB().allowElite = v; OFA.Recompute() end },
    { Tr("Blizzard waypoint on the step"), Tr("Marker on map and tracker."),
      function() return DB().waypoint end, function(v) DB().waypoint = v; OFA.Recompute() end },
    { Tr("On-screen arrow"), Tr("With the distance to the next step."),
      function() return DB().arrow end, function(v) DB().arrow = v; OFA.Recompute() end },
    { Tr("Show the \"Next step\" box"), Tr("The compact HUD."),
      function() return DB().shown ~= false end, function(v) if v then OFA.UI.Show() else OFA.UI.Hide() end end },
    { Tr("Lock box and arrow position"), Tr("No dragging."),
      function() return DB().locked end, function(v) DB().locked = v end },
    { Tr("Dungeon quests"), Tr("Inside the route (group needed)."),
      function() return DB().dungeons ~= false end, function(v) DB().dungeons = v; OFA.Recompute() end },
    { Tr("Minimap button"), Tr("Shift + right-click: opens the route."),
      function() return not DB().minimap.hide end, function(v) OFA.Minimap.SetShown(v) end },
    { Tr("Markers on NPCs and mobs"), Tr("Star over the step NPC, skull over its mobs."),
      function() return DB().marks ~= false end, function(v) OFA.Marks.Toggle(v) end },
  }
  for i, sp in ipairs(specs) do
    toggles[i] = K.toggleRow(panel, -80 - (i - 1) * 40, sp[1], sp[2], sp[3], sp[4], 38, 270)
    toggles[i]:SetPoint("TOPLEFT", 10, -80 - (i - 1) * 40)
  end

  -- zones: chosen in the window (there are many)
  K.text(panel, 10, 310, -62, 200, "LEFT", GOLD):SetText(Tr("ZONES"))
  local bz = K.button(panel, Tr("Choose zones..."), 240, 24, function() OFA.Window.Toggle("zones") end)
  bz:SetPoint("TOPLEFT", 304, -80)
  local bz2 = K.button(panel, Tr("Use the recommended zones"), 240, 24, function()
    local raceID = OFA.RaceID()
    SousouPathDB.zones = OFA.ZonePicker.Path(raceID, OFA.PlayerFaction, UnitLevel("player"))
    OFA.Recompute()
  end)
  bz2:SetPoint("TOPLEFT", 304, -110)

  -- quest pins (right column, below the zones)
  K.text(panel, 10, 310, -172, 200, "LEFT", GOLD):SetText("MAP")
  local pinSpecs = {
    { Tr("Quests on the map"), "map" },
    { Tr("Quests on the minimap"), "minimap" },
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
  local b1 = K.button(panel, Tr("Open the SousouPath window"), 240, 24, function() OFA.Window.Toggle("route") end)
  b1:SetPoint("TOPLEFT", 16, -412)
  local b2 = K.button(panel, Tr("Run the setup wizard again"), 240, 24, function() OFA.Wizard.Open() end)
  b2:SetPoint("TOPLEFT", 16, -442)
  local b3 = K.button(panel, Tr("Restore ignored quests and dungeons"), 240, 24, function()
    SousouPathDB.ignored = {}
    SousouPathDB.ignoredDungeons = {}
    OFA.Recompute()
  end)
  b3:SetPoint("TOPLEFT", 16, -472)
  -- language: right column, under the box style (the left column ends with the toggles and the buttons)
  langSel = K.langPicker(panel, 240)
  langSel:SetPoint("TOPLEFT", 304, -326)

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
  if langSel then langSel.refresh() end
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
      error(Tr("no menu API"))
    end
  end)
  if not ok then OFA.Say(Tr("open the game menu > Options > AddOns > SousouPath")) end
end
