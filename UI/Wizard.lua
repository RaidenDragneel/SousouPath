local ADDON, OFA = ...
local Tr = OFA.T
local U = OFA.Util
local K = OFA.UIKit
local W = {}
OFA.Wizard = W

local GOLD = K.GOLD
local WHITEHEX, OFF = "|cffffffff", "|r"
local STEP_NAMES = { "Welcome", "Zones", "Options", "Your route" }
local NSTEPS = #STEP_NAMES
local PW, PH = 580, 330           -- content panel size

local frame, panels, step, choice, applied
local ui = {}



---------------------------------------------------------------- helpers
local function para(parent, size, x, y, w, color)
  local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  if STANDARD_TEXT_FONT then fs:SetFont(STANDARD_TEXT_FONT, size, "") end
  fs:SetPoint("TOPLEFT", x, y)
  fs:SetWidth(w)
  fs:SetJustifyH("LEFT")
  fs:SetWordWrap(true)
  if color then fs:SetTextColor(color[1], color[2], color[3]) end
  return fs
end

local function newPanel()
  local p = CreateFrame("Frame", nil, frame)
  p:SetSize(PW, PH)
  p:SetPoint("TOPLEFT", 30, -118)
  p:Hide()
  return p
end

local function charInfo()
  local name = UnitName and UnitName("player") or "?"
  local race = UnitRace("player")
  local raceID = OFA.RaceID()
  local class = UnitClass("player")
  return name, race or "?", class or "?", UnitLevel("player") or 1, raceID or 0
end

---------------------------------------------------------------- panels
local function buildWelcome(p)
  ui.hello = para(p, 18, 0, 0, PW)
  ui.who = para(p, 13, 0, -30, PW, GOLD)
  para(p, 12, 0, -62, PW, { 0.85, 0.85, 0.85 }):SetText(
    Tr("SousouPath takes you from level 1 to 60: pick the zones you want to level in and it builds the best route by ")
      .. Tr("itself (class quests and dungeons included), checking what you have already done. Then you follow it like a ")
      .. Tr("guide. You can change everything any time with /sp."))
  -- flight points: the game tells which ones you know only on a flight master's map
  local b = CreateFrame("Frame", nil, p)
  b:SetSize(PW, 46)
  b:SetPoint("TOPLEFT", 0, -112)
  local bg = b:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.10)
  local edge = b:CreateTexture(nil, "BORDER"); edge:SetPoint("TOPLEFT"); edge:SetPoint("BOTTOMLEFT"); edge:SetWidth(3)
  edge:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
  b.text = para(b, 11, 12, -7, PW - 160, { 0.92, 0.88, 0.75 })
  b.go = K.button(b, Tr("Show the way"), 120, 22, function()
    local ctx = OFA.BuildContext()
    local fm = ctx.pos and OFA.Guide.NearestService("flight", ctx, ctx.pos)
    if fm and OFA.Arrow then OFA.Arrow.Detour(fm) end
  end)
  b.go:SetPoint("RIGHT", -10, 0)
  ui.flightBanner = b
  ui.lang = K.langPicker(p, 200)
  ui.lang:SetPoint("TOPRIGHT", 0, 0)
  ui.note = para(p, 11, 0, -172, PW, { 0.65, 0.65, 0.65 })
end

-- worth going to the flight master before building the route? Only if you probably know flights already (level 15+,
-- or quests done outside your starting zone) and the nearest flight master is close (about 3 minutes or less):
-- a new character knows none, and a long walk there costs more than the route can save.
local FM_NEAR = 1200       -- yards (or the travel to another zone converted to yards)
function W.FlightsWorthIt(ctx)
  ctx = ctx or OFA.BuildContext()
  local start = OFA.RaceStart[OFA.RaceID() or 0]
  local away = 0
  for z in pairs(ctx.known or {}) do
    local Z = OFA.Zones[z]
    if Z and not Z.hub and z ~= start and not (Z.race and Z.race == OFA.RaceID()) then away = away + 1 end
  end
  if (ctx.level or 1) < 15 and away == 0 then return false end
  if not ctx.pos then return false end
  local fm, cost = OFA.Guide.NearestService("flight", ctx, ctx.pos)
  return fm ~= nil and (cost or math.huge) <= FM_NEAR
end

-- the flight banner: "go to the nearest flight master" until its map was opened once, then how many were read
function W.RefreshFlights()
  local b = ui.flightBanner
  if not b then return end
  local level = UnitLevel("player") or 1
  local CDB = SousouPathCharDB
  if CDB and CDB.flightsRead then
    b.text:SetText(Tr("|cff7fe07fFlight points read: ") .. U.count(CDB.flights or {}) .. Tr(" zones.|r The route uses the flights you really know."))
    b.go:Hide(); b:Show()
  elseif W.FlightsWorthIt() then
    b.text:SetText(Tr("For the best route, go to the nearest flight master and open its map: SousouPath reads the ")
      .. Tr("flights you know (the game shows them only there). Then continue."))
    b.go:Show(); b:Show()
  else
    b:Hide()          -- no flights known yet, or the flight master is far: not worth the trip
  end
end

-- a flight master's map was opened: refresh the banner, and the summary if it is shown (route with the real flights)
function W.OnFlights()
  if not (frame and frame:IsShown()) then return end
  W.RefreshFlights()
  if step == NSTEPS then W.Go(NSTEPS) end
end

local function refreshWelcome()
  local name, race, class, level, raceID = charInfo()
  ui.hello:SetText(Tr("Hi, ") .. WHITEHEX .. name .. OFF .. "!")
  ui.who:SetText(string.format(Tr("%s %s  -  level %d"), race, class, level))
  local notes = {}
  if level >= (OFA.MAX_LEVEL or 60) then
    notes[#notes + 1] = Tr("You are at max level: SousouPath is for leveling and stays off on this character.")
  end
  notes[#notes + 1] = Tr("Data: Questie (Forever), including the new Forever quests and dungeons. New quests not yet in the database will show in your log but not in the plan.")
  ui.note:SetText(table.concat(notes, "\n\n"))
end

local function buildZones(p)
  ui.zhint = para(p, 11, 0, 0, 380, { 0.7, 0.7, 0.7 })
  local b = K.button(p, Tr("Use the recommended path"), 190, 22, function()
    local _, _, _, level, raceID = charInfo()
    choice.zones = OFA.ZonePicker.Path(raceID, OFA.PlayerFaction, level)
    ui.banners.autoCollapse()
    ui.banners.layout()
    W.RefreshZones()
  end)
  b:SetPoint("TOPRIGHT", 0, 0)
  ui.banners = K.zoneBanners(p, {
    x = 0, y = -34, w = PW, h = PH - 38,
    isOn = function(a) return choice.zones[a] and true or false end,
    onToggle = function(a) choice.zones[a] = (not choice.zones[a]) or nil; W.RefreshZones() end,
    faction = function() return OFA.PlayerFaction end,
    level = function() return (select(4, charInfo())) end,
  })
end

function W.RefreshZones()
  if ui.zhint then
    local n = 0
    for _ in pairs(choice.zones) do n = n + 1 end
    local lvl = select(4, charInfo())
    local hidden = (ui.banners and ui.banners.hidden or 0)
    local text = string.format(Tr("Pick ALL the zones of your path to 60 (not just those for your level): the route orders them by XP/hour. Zones selected: %d%s"),
      n, hidden > 0 and string.format(Tr("  |  %d zones below level %d hidden"), hidden, lvl) or "")
    local foreign = OFA.ZonePicker.ForeignStarts(choice.zones, OFA.RaceID())
    if #foreign > 0 then
      -- two lines at most (the banners start right below): the warning replaces the general hint
      local f = foreign[1]
      text = string.format(Tr("|cffff9a4d%s is the %s starting zone%s: a long trip for you, some quests are for them only.|r Selected: %d"),
        f.name, Tr(f.race), #foreign > 1 and string.format(" (+%d)", #foreign - 1) or "", n)
    end
    ui.zhint:SetText(text)
  end
end

local function buildOptions(p)
  local specs = {
    { Tr("Dungeon quests in the route"), Tr("They give a lot of XP: the route includes them even outside your zones (group needed)."), "dungeons" },
    { Tr("Expand zones automatically"), Tr("When your zones run out of quests, adds the best nearby zone."), "autoZones" },
    { Tr("Group elite quests"), Tr("Quests with elites you cannot beat alone. Off: only those you outlevel by 4 or more."), "allowElite" },
    { Tr("Blizzard map pin on the step"), Tr("Off by default: the arrow and its radar already guide you."), "waypoint" },
    { Tr("On-screen arrow"), Tr("Arrow with the distance to the next step. Drag it wherever you like."), "arrow" },
    { Tr("Show the \"Next step\" box"), Tr("The compact list with the quests of the current stop."), "shown" },
    { Tr("Lock box and arrow position"), Tr("Prevents dragging them by mistake."), "locked" },
  }
  ui.opts = {}
  for i, sp in ipairs(specs) do
    local key = sp[3]
    ui.opts[i] = K.toggleRow(p, -(i - 1) * 44, sp[1], sp[2],
      function() return choice[key] end, function(v) choice[key] = v end, 42, PW)
  end
end

-- Summary: a spinner while the route 1 -> 60 is built (one plan per frame, the game never freezes),
-- then the result: hours, quests, dungeons, zones, the path zone by zone and the first steps.
local Sk = OFA.Skin
local MIN_SPIN = 0.8                      -- seconds: the spinner is shown at least this long

local function tile(parent, x, y, w, h)
  local t = CreateFrame("Frame", nil, parent)
  t:SetSize(w, h)
  t:SetPoint("TOPLEFT", x, y)
  t.card = Sk.Round(t, "BACKGROUND", 0)
  t.card:Layout(9, 0)
  t.card:Color({ 0.090, 0.075, 0.122, 0.95 })
  t.big = para(t, 20, 14, -10, w - 20, { 1, 1, 1 })
  t.small = para(t, 10, 14, -38, w - 20, { 0.58, 0.63, 0.73 })
  return t
end

local function buildSummary(p)
  -- building
  local load = CreateFrame("Frame", nil, p)
  load:SetAllPoints()
  ui.load = load
  ui.spin = load:CreateTexture(nil, "ARTWORK")
  ui.spin:SetTexture(Sk.M("spinner"))
  ui.spin:SetSize(64, 64)
  ui.spin:SetPoint("TOP", 0, -60)
  ui.spin:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], 1)
  ui.spinDot = load:CreateTexture(nil, "OVERLAY")
  ui.spinDot:SetTexture(Sk.M("disc"))
  ui.spinDot:SetSize(10, 10)
  ui.spinDot:SetPoint("CENTER", ui.spin, "CENTER")
  ui.spinDot:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], 0.5)
  ui.loadTitle = para(load, 16, 0, -150, PW, { 1, 1, 1 })
  ui.loadTitle:SetJustifyH("CENTER")
  ui.loadTitle:SetText(Tr("Building your route..."))
  ui.loadInfo = para(load, 11, 0, -176, PW, { 0.58, 0.63, 0.73 })
  ui.loadInfo:SetJustifyH("CENTER")
  ui.loadBarBg = Sk.Pill(load, "ARTWORK")
  ui.loadBarBg:Color({ 0.090, 0.075, 0.122, 1 })
  ui.loadBarBg:Place(load, "TOPLEFT", (PW - 320) / 2, -204, 320, 6)
  ui.loadBar = Sk.Pill(load, "OVERLAY")
  ui.loadBar:Color({ GOLD[1], GOLD[2], GOLD[3], 1 })

  -- result
  local res = CreateFrame("Frame", nil, p)
  res:SetAllPoints()
  ui.res = res
  ui.tiles = {}
  local tw = (PW - 3 * 12) / 4
  for i = 1, 4 do ui.tiles[i] = tile(res, (i - 1) * (tw + 12), 0, tw, 60) end
  K.text(res, 10, 0, -76, 300, "LEFT", GOLD):SetText(Tr("YOUR PATH"))
  ui.path = {}
  for i = 1, 14 do
    local col, row = (i <= 7) and 0 or 1, (i - 1) % 7
    local r = CreateFrame("Frame", nil, res)
    r:SetSize(PW / 2 - 12, 18)
    r:SetPoint("TOPLEFT", col * (PW / 2 + 6), -94 - row * 19)
    r.dot = r:CreateTexture(nil, "ARTWORK")
    r.dot:SetTexture(Sk.M("disc"))
    r.dot:SetSize(7, 7)
    r.dot:SetPoint("LEFT", 2, 0)
    r.dot:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], 1)
    r.name = K.text(r, 12, 16, -2, PW / 2 - 100)
    r.lv = K.text(r, 11, PW / 2 - 92, -3, 70, "RIGHT", { 0.58, 0.63, 0.73 })
    ui.path[i] = r
  end
  K.text(res, 10, 0, -236, 300, "LEFT", GOLD):SetText(Tr("FIRST STEPS"))
  ui.first = para(res, 12, 0, -254, PW, { 0.93, 0.95, 1 })
  ui.sum = para(res, 10, 0, -282, PW, { 0.58, 0.63, 0.73 })
  ui.sum2 = para(res, 10, 0, -300, PW, { 0.45, 0.50, 0.60 })
  res:Hide()

  -- driver: one plan per frame + spinner rotation
  ui.driver = CreateFrame("Frame", nil, p)
  ui.driver:SetScript("OnUpdate", function(_, el)
    if not ui.sim then return end
    el = el or 0.016
    ui.angle = (ui.angle or 0) - el * 5
    if ui.spin.SetRotation then ui.spin:SetRotation(ui.angle) end
    ui.simT = (ui.simT or 0) + el
    if not ui.sim.done then OFA.Sim.Advance(ui.sim) end
    local sm = OFA.Sim.Summary(ui.sim)
    if ui.sim.planned and not ui.sim.done then
      ui.loadInfo:SetText(string.format(Tr("%d quests  \194\183  shortening the trips..."), sm.quests))
    else
      ui.loadInfo:SetText(string.format(Tr("level %d  \194\183  %d quests  \194\183  %d dungeons"), ui.sim.ctx.level, sm.quests, sm.dungeons))
    end
    local frac = math.max(0.02, math.min(1, sm.progress))
    ui.loadBar:Place(ui.load, "TOPLEFT", (PW - 320) / 2, -204, 320 * frac, 6)
    if ui.sim.done and ui.simT >= MIN_SPIN then
      W.ShowResult(sm)
      ui.lastSim = ui.sim                -- this simulation becomes your route when you press Finish
      ui.sim = nil
    end
  end)
end

local function yn(v) return v and Tr("yes") or Tr("no") end

function W.ShowResult(sm)
  ui.lastSummary = sm
  -- the route's hours at your pace (learned in the past sessions), as the box and the window will show them
  local pace = OFA.Learn and OFA.Learn.Pace()
  if pace and not sm.paced then sm.hours, sm.paced = sm.hours * pace, true end
  ui.load:Hide()
  ui.res:Show()
  local maxL = OFA.MAX_LEVEL or 60
  local t = ui.tiles
  if sm.reached then
    t[1].big:SetText(string.format("~%d h", math.floor(sm.hours + 0.5)))
    t[1].small:SetText(Tr("to level ") .. maxL)
  else
    t[1].big:SetText(Tr("lvl ") .. sm.toLevel)
    t[1].small:SetText(string.format(Tr("in ~%d h (add zones to go on)"), math.floor(sm.hours + 0.5)))
  end
  t[2].big:SetText(tostring(sm.quests)); t[2].small:SetText(Tr("quests"))
  t[3].big:SetText(tostring(sm.dungeons)); t[3].small:SetText(choice.dungeons and Tr("dungeon runs") or "dungeons (off)")
  t[4].big:SetText(tostring(#sm.zones)); t[4].small:SetText(Tr("main zones"))
  t[1].big:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
  for i, r in ipairs(ui.path) do
    local z = sm.zones[i]
    if z then
      r.name:SetText(z.name)
      r.lv:SetText(z.from == z.to and (Tr("lvl ") .. z.from) or string.format(Tr("lvl %d-%d"), z.from, z.to))
      r:Show()
    else
      r:Hide()
    end
  end
  if #sm.zones > #ui.path then
    local r = ui.path[#ui.path]
    r.name:SetText(string.format(Tr("+%d more zones"), #sm.zones - #ui.path + 1))
    r.lv:SetText("")
  end
  ui.first:SetText(#sm.firstStops > 0 and table.concat(sm.firstStops, "   \226\128\186   ") or "-")
  ui.sum:SetText(string.format(Tr("Dungeons %s  \194\183  Expand zones %s  \194\183  Elite %s  \194\183  Arrow %s  \194\183  Box %s"),
    yn(choice.dungeons), yn(choice.autoZones), yn(choice.allowElite), yn(choice.arrow), yn(choice.shown)))
  ui.sum2:SetText(Tr("Estimates from the quest database: real times depend on how you play. Press Finish to start; /sp wizard runs this setup again."))
end

local function refreshSummary()
  ui.res:Hide()
  ui.load:Show()
  ui.lastSummary = nil
  local level = UnitLevel("player") or 1
  if level >= (OFA.MAX_LEVEL or 60) then
    ui.sim = nil
    ui.loadTitle:SetText(Tr("You are at max level"))
    ui.loadInfo:SetText(Tr("SousouPath is for leveling: nothing to plan on this character."))
    ui.spin:Hide(); ui.spinDot:Hide()
    return
  end
  ui.spin:Show(); ui.spinDot:Show()
  ui.loadTitle:SetText(Tr("Building your route..."))
  local ctx = OFA.BuildContext()
  ctx.zones = U.copy(choice.zones)
  ctx.dungeons = choice.dungeons
  ctx.allowElite = choice.allowElite
  ctx.autoZones = choice.autoZones
  ui.sim = OFA.Sim.New(ctx)
  ui.sim.sliceMs = 25            -- you are waiting for it: bigger slices, the spinner still turns
  ui.simT = 0
  ui.loadInfo:SetText("")
  ui.loadBar:Place(ui.load, "TOPLEFT", (PW - 320) / 2, -204, 6, 6)
end

---------------------------------------------------------------- window
local function apply()
  local DB = SousouPathDB
  DB.zones = U.copy(choice.zones)
  DB.dungeons = choice.dungeons
  DB.autoZones = choice.autoZones
  DB.allowElite = choice.allowElite
  DB.waypoint = choice.waypoint
  DB.arrow = choice.arrow
  DB.shown = choice.shown
  DB.locked = choice.locked
  DB.wizardDone = true
  applied = true
  frame:Hide()
  -- the route shown in the summary is the one you follow; built with these same choices, so it is saved as is.
  -- If the summary was not reached (Skip), it is built in the background.
  local st = ui.lastSim
  ui.lastSim = nil
  if st and st.done and OFA.Route then
    OFA.Route.Store(st, OFA.Route.Signature(DB))
  elseif OFA.Route then
    OFA.Route.Clear()
  end
  if OFA.UI then
    if DB.shown then OFA.UI.Show() else OFA.UI.Hide() end
  end
  OFA.Recompute()
end
W.Finish = function() if frame then apply() end end
function W.Banners() return ui.banners end
function W.Choice() return choice end
function W.LastSummary() return ui.lastSummary end

function W.Go(n)
  step = math.max(1, math.min(NSTEPS, n))
  if step ~= NSTEPS then ui.sim = nil; ui.lastSim = nil end
  for i, p in ipairs(panels) do
    if i == step then p:Show() else p:Hide() end
  end
  ui.title:SetText(string.format(Tr("STEP %d OF %d  -  %s"), step, NSTEPS, Tr(STEP_NAMES[step]):upper()))
  ui.num:SetText(tostring(step))
  for i, seg in ipairs(ui.segs) do
    if i <= step then seg:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1) else seg:SetColorTexture(1, 1, 1, 0.12) end
  end
  if step == 1 then ui.back:Hide() else ui.back:Show() end
  ui.next.label:SetText(step == NSTEPS and Tr("Finish") or Tr("Next"))
  if step == 1 then refreshWelcome(); W.RefreshFlights(); if ui.lang then ui.lang.refresh() end
  elseif step == 2 then
    if not ui.bannersReady then
      ui.bannersReady = true
      ui.banners.autoCollapse()
    end
    ui.banners.layout()
    W.RefreshZones()
  elseif step == 3 then for _, t in ipairs(ui.opts) do t.refresh() end
  else refreshSummary() end
end

local function build()
  frame = CreateFrame("Frame", "SousouPathWizard", UIParent, "BackdropTemplate")
  frame:SetSize(640, 540)
  frame:SetPoint("CENTER")
  frame:SetFrameStrata("FULLSCREEN_DIALOG")
  frame:SetClampedToScreen(true)
  frame:SetMovable(true)
  frame:EnableMouse(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", function(self) self:StartMoving() end)
  frame:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
  if frame.SetBackdrop then
    frame:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    frame:SetBackdropColor(0.063, 0.051, 0.090, 0.98)
    frame:SetBackdropBorderColor(0.420, 0.322, 0.149, 1)
  end

  OFA.Theme.OuterFrame(frame)
  frame.deco = OFA.Theme.Corners(frame, 44, 5)
  local header = CreateFrame("Frame", nil, frame)
  header:SetPoint("TOPLEFT", 1, -1)
  header:SetPoint("TOPRIGHT", -1, -1)
  header:SetHeight(72)
  if header.SetClipsChildren then header:SetClipsChildren(true) end
  local base = header:CreateTexture(nil, "BACKGROUND")
  base:SetAllPoints()
  K.gradient(base, { 0.063, 0.051, 0.090, 1 }, { 0.075, 0.059, 0.098, 1 })
  local glow = header:CreateTexture(nil, "BORDER")
  glow:SetTexture(OFA.Theme.MEDIA .. "fade")
  glow:SetAllPoints()
  glow:SetVertexColor(0.878, 0.698, 0.353, 0.07)
  local hz = K.solid(header, "OVERLAY", { 0.420, 0.322, 0.149, 1 })
  hz:SetPoint("BOTTOMLEFT"); hz:SetPoint("BOTTOMRIGHT"); hz:SetHeight(1)
  local ring = header:CreateTexture(nil, "ARTWORK")
  ring:SetSize(50, 50)
  ring:SetPoint("LEFT", 18, 0)
  ring:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
  K.circle(ring, header)
  local inner = header:CreateTexture(nil, "OVERLAY")
  inner:SetSize(43, 43)
  inner:SetPoint("CENTER", ring, "CENTER")
  inner:SetColorTexture(0.063, 0.051, 0.090, 1)
  K.circle(inner, header)
  ui.num = header:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  OFA.Theme.Title(ui.num, 20)
  ui.num:SetPoint("CENTER", ring, "CENTER")
  ui.num:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
  local t = header:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  OFA.Theme.Title(t, 20)
  t:SetPoint("TOPLEFT", 82, -16)
  t:SetTextColor(0.941, 0.788, 0.471)
  t:SetText("SousouPath")
  local sub = header:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  if STANDARD_TEXT_FONT then sub:SetFont(STANDARD_TEXT_FONT, 9, "") end
  sub:SetPoint("TOPLEFT", 84, -43)
  sub:SetTextColor(0.71, 0.68, 0.76)
  sub:SetText(Tr("INITIAL SETUP"))

  ui.title = K.text(frame, 11, 30, -88, PW, "LEFT", GOLD)
  ui.segs = {}
  local segW = (PW - (NSTEPS - 1) * 6) / NSTEPS
  for i = 1, NSTEPS do
    local seg = K.solid(frame, "ARTWORK", { 1, 1, 1, 0.12 })
    seg:SetSize(segW, 3)
    seg:SetPoint("TOPLEFT", 30 + (i - 1) * (segW + 6), -106)
    ui.segs[i] = seg
  end

  panels = {}
  for i = 1, NSTEPS do panels[i] = newPanel() end
  buildWelcome(panels[1])
  buildZones(panels[2])
  buildOptions(panels[3])
  buildSummary(panels[4])

  ui.back = K.button(frame, Tr("Back"), 100, 26, function() W.Go(step - 1) end)
  ui.back:SetPoint("BOTTOMLEFT", 30, 16)
  ui.next = K.button(frame, Tr("Next"), 100, 26, function()
    if step >= NSTEPS then apply() else W.Go(step + 1) end
  end)
  ui.next:SetPoint("BOTTOMRIGHT", -30, 16)
  local skip = CreateFrame("Button", nil, frame)
  skip:SetSize(240, 16)
  skip:SetPoint("BOTTOM", 0, 22)
  local sfs = skip:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  sfs:SetAllPoints()
  sfs:SetText(Tr("Skip and use the default settings"))
  skip:SetScript("OnEnter", function() sfs:SetTextColor(1, 1, 1) end)
  skip:SetScript("OnLeave", function() sfs:SetTextColor(0.5, 0.5, 0.5) end)
  skip:SetScript("OnClick", function()
    if SousouPathDB then SousouPathDB.wizardDone = true end
    frame:Hide()
  end)

  -- closed with Escape (e.g. the key that skips the intro movie of a new character): not done, it comes back at the
  -- next login; only "Skip" and the last step mark it done
  if UISpecialFrames then table.insert(UISpecialFrames, "SousouPathWizard") end
  frame:Hide()
end

function W.Open()
  if not frame then build() end
  local DB = SousouPathDB
  local _, _, _, level, raceID = charInfo()
  local zones = {}
  for a in pairs(DB.zones or {}) do              -- keep only the zones still useful at this level
    local Z = OFA.Zones[a]
    if Z and OFA.ZonePicker.Useful(Z, level) then zones[a] = true end
  end
  if U.count(zones) == 0 then zones = OFA.ZonePicker.Path(raceID, OFA.PlayerFaction, level) end
  choice = {
    zones = zones,
    dungeons = DB.dungeons ~= false,
    autoZones = DB.autoZones ~= false,
    allowElite = DB.allowElite and true or false,
    waypoint = DB.waypoint and true or false,
    arrow = DB.arrow ~= false,
    shown = DB.shown ~= false,
    locked = DB.locked and true or false,
  }
  applied = false
  ui.bannersReady = false
  frame:Show()
  W.Go(1)
end
