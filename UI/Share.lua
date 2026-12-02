local ADDON, OFA = ...
-- "Share data": your quest facts (Core/Recorder.lua) as one text to copy and post where the author collects them
-- (a form of the project on GitHub): they go into the next version of the addon for everyone
-- (tools/merge_reports.py, which also reads these texts). Works without the background sharing (Core/Sync.lua),
-- which needs other players online.
-- A chat reminder, at most every 2 days, when you have recorded new facts since you last shared.
local SH = {}
OFA.Share = SH
local Tr = OFA.T

local TAG = "SP1"
local REMIND_FACTS, REMIND_DAYS = 15, 2

local function contrib() return OFA.Recorder and OFA.Recorder.DB() end
local function day() return math.floor((time and time() or 0) / 86400) end

-- the text to share: SP1:<code>:<version>:<report>
function SH.Export()
  local c = contrib()
  if not c then return "" end
  return string.format("%s:%s:%d:%s", TAG, c.id, c.v or 0, OFA.Community.Encode(c.q))
end

-- players whose facts you have: you, the reports of this version, the ones received
function SH.Players()
  local seen = {}
  local n = 0
  local c = contrib()
  if c and next(c.q) then n = 1; seen[c.id] = true end
  for _, r in ipairs(OFA.CommunityReportList or {}) do
    if not seen[r[1]] then seen[r[1]] = true; n = n + 1 end
  end
  for cid in pairs((SousouPathDB.sync and SousouPathDB.sync.reports) or {}) do
    if not seen[cid] then seen[cid] = true; n = n + 1 end
  end
  return n
end

-- facts recorded since you last shared
function SH.NewFacts()
  local c = contrib()
  if not c then return 0 end
  return (c.v or 0) - (c.sharedV or 0)
end

---------------------------------------------------------------- the window
-- where players paste the text: the Share data page (tools/share-worker, Cloudflare). No addon can open a web page,
-- so it is shown to copy.
SH.URL = "https://sousoupath-share.sousoupath-wow.workers.dev"

-- what your text holds
function SH.Stats()
  local c = contrib()
  local t = { quests = 0, givers = 0, turnins = 0, spots = 0, missing = 0, notes = 0 }
  for _, e in pairs((c and c.q) or {}) do
    t.quests = t.quests + 1
    if e.a then t.givers = t.givers + 1 end
    if e.f then t.turnins = t.turnins + 1 end
    t.spots = t.spots + #(e.o or {})
    if e.m then t.missing = t.missing + 1 end
    if e.n then t.notes = t.notes + 1 end
  end
  return t
end

local f
-- what your line holds, as the list of quest states in the sidebar of the main window
local STATS = {
  { "givers", { 1.00, 0.82, 0.00 }, function() return Tr("Quest givers") end },
  { "turnins", { 0.30, 0.90, 0.40 }, function() return Tr("Turn-ins") end },
  { "spots", { 0.40, 0.80, 1.00 }, function() return Tr("Objective spots") end },
  { "missing", { 0.95, 0.45, 0.40 }, function() return Tr("Quests not offered") end },
  { "notes", { 0.90, 0.73, 0.40 }, function() return Tr("Notes") end },
}

-- the window in the style of the SousouPath window (UI/Window.lua): starry header with the emblem,
-- a sidebar with your numbers, the steps on the right, the footer with the red button
local function K() return OFA.UIKit end
local function editLine(parent, x, y, w)
  local box = CreateFrame("Frame", nil, parent)
  box:SetSize(w, 24)
  box:SetPoint("TOPLEFT", x, y)
  local bg = K().solid(box, "BACKGROUND", { 0.105, 0.12, 0.175, 1 })
  bg:SetAllPoints()
  K().frameBorder(box, { 0.24, 0.26, 0.36, 1 })
  local e = CreateFrame("EditBox", nil, box)
  e:SetPoint("TOPLEFT", 8, -2)
  e:SetPoint("BOTTOMRIGHT", -8, 2)
  e:SetAutoFocus(false)
  e:SetFontObject(GameFontHighlightSmall)
  if e.SetMaxLetters then e:SetMaxLetters(0) end
  e:SetScript("OnEscapePressed", function() parent:Hide() end)
  -- read only: whatever is typed, the text comes back (so a stray key cannot spoil it)
  e:SetScript("OnTextChanged", function(self, user) if user and self.value then self:SetText(self.value); self:HighlightText() end end)
  e:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
  return e
end
local function step(parent, n, y, label)
  local UK = K()
  local num = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  if STANDARD_TEXT_FONT then num:SetFont(STANDARD_TEXT_FONT, 18, "") end
  num:SetPoint("TOPLEFT", 214, y + 2)
  num:SetTextColor(UK.GOLD[1], UK.GOLD[2], UK.GOLD[3])
  num:SetText(n)
  local t = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  if STANDARD_TEXT_FONT then t:SetFont(STANDARD_TEXT_FONT, 11, "") end
  t:SetPoint("TOPLEFT", 236, y)
  t:SetWidth(350)
  t:SetJustifyH("LEFT")
  t:SetText(label)
  return t
end
local function build()
  local UK = K()
  local GOLD = UK.GOLD
  f = CreateFrame("Frame", "SousouPathShare", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  f:SetSize(600, 340)
  f:SetPoint("CENTER")
  f:SetFrameStrata("DIALOG")
  f:SetClampedToScreen(true)
  f:EnableMouse(true)
  f:SetMovable(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)
  if f.SetBackdrop then
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    f:SetBackdropColor(0.075, 0.094, 0.145, 0.97)
    f:SetBackdropBorderColor(0.29, 0.30, 0.38, 1)
  end
  if UISpecialFrames then table.insert(UISpecialFrames, "SousouPathShare") end

  -- header: night sky, the emblem with the quests you recorded, the title
  local head = CreateFrame("Frame", nil, f)
  head:SetPoint("TOPLEFT", 1, -1)
  head:SetPoint("TOPRIGHT", -1, -1)
  head:SetHeight(72)
  if head.SetClipsChildren then head:SetClipsChildren(true) end
  local base = head:CreateTexture(nil, "BACKGROUND")
  base:SetAllPoints()
  UK.gradient(base, { 0.075, 0.094, 0.145, 1 }, { 0.16, 0.19, 0.31, 1 })
  local moon = head:CreateTexture(nil, "BORDER")
  moon:SetSize(70, 70)
  moon:SetPoint("BOTTOMRIGHT", -120, -30)
  moon:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.18)
  UK.circle(moon, head)
  local seed = 11
  local function rnd() seed = (seed * 1103515245 + 12345) % 2147483648; return seed / 2147483648 end
  for i = 1, 30 do
    local st = head:CreateTexture(nil, "ARTWORK")
    local sz = (rnd() < 0.15) and 2.5 or 1.5
    st:SetSize(sz, sz)
    st:SetPoint("TOPLEFT", 260 + rnd() * 320, -4 - rnd() * 64)
    st:SetColorTexture(1, 1, 1, 0.25 + rnd() * 0.55)
  end
  local line = UK.solid(head, "OVERLAY", { GOLD[1], GOLD[2], GOLD[3], 0.30 })
  line:SetPoint("BOTTOMLEFT", 0, 0)
  line:SetPoint("BOTTOMRIGHT", 0, 0)
  line:SetHeight(1)
  local ring = head:CreateTexture(nil, "ARTWORK")
  ring:SetSize(50, 50)
  ring:SetPoint("LEFT", 16, 0)
  ring:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
  UK.circle(ring, head)
  local inner = head:CreateTexture(nil, "OVERLAY")
  inner:SetSize(44, 44)
  inner:SetPoint("CENTER", ring, "CENTER")
  inner:SetColorTexture(0.075, 0.094, 0.145, 1)
  UK.circle(inner, head)
  f.count = head:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  if STANDARD_TEXT_FONT then f.count:SetFont(STANDARD_TEXT_FONT, 16, "") end
  f.count:SetPoint("CENTER", ring, "CENTER")
  f.count:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
  local title = head:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  if STANDARD_TEXT_FONT then title:SetFont(STANDARD_TEXT_FONT, 19, "") end
  title:SetPoint("TOPLEFT", 80, -18)
  title:SetText(Tr("Share your data"))
  f.sub = head:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  if STANDARD_TEXT_FONT then f.sub:SetFont(STANDARD_TEXT_FONT, 9, "") end
  f.sub:SetPoint("TOPLEFT", 82, -44)
  f.sub:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
  local x = UK.button(head, "X", 26, 22, function() f:Hide() end)
  x:SetPoint("TOPRIGHT", -10, -10)

  -- sidebar: what your line holds
  UK.text(f, 10, 16, -86, 170, "LEFT", GOLD):SetText(Tr("YOUR LINE HOLDS"))
  f.stat = {}
  for i, sp in ipairs(STATS) do
    local y = -106 - (i - 1) * 20
    local sq = UK.solid(f, "ARTWORK", { sp[2][1], sp[2][2], sp[2][3], 1 })
    sq:SetSize(8, 8)
    sq:SetPoint("TOPLEFT", 18, y - 3)
    local t = UK.text(f, 11, 32, y, 120, "LEFT", sp[2])
    local v = UK.text(f, 11, 132, y, 50, "RIGHT", { 1, 1, 1 })
    f.stat[sp[1]] = { t, sp[3], v }
  end
  f.status = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  f.status:SetPoint("TOPLEFT", 16, -214)
  f.status:SetWidth(170)
  f.status:SetJustifyH("LEFT")
  local div = UK.solid(f, "ARTWORK", { 0.24, 0.26, 0.36, 0.55 })
  div:SetPoint("TOPLEFT", 198, -84)
  div:SetSize(1, 210)

  -- the steps
  step(f, "1", -88, Tr("Open this page in your browser"))
  f.url = editLine(f, 236, -106, 348)
  step(f, "2", -144, Tr("Copy your line: it's already selected, press Ctrl+C"))
  f.data = editLine(f, 236, -162, 348)
  step(f, "3", -200, Tr("Paste it into the box on the page (not the address bar) and press Send"))
  local priv = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  priv:SetPoint("TOPLEFT", 236, -236)
  priv:SetWidth(348)
  priv:SetJustifyH("LEFT")
  priv:SetText(Tr("Only quest facts with their positions and your quest notes: no items, gold, or character, guild or account names. It goes into the next version for every player."))

  -- footer, like the main window
  local fl = UK.solid(f, "ARTWORK", { 0.24, 0.26, 0.36, 0.55 })
  fl:SetPoint("BOTTOMLEFT", 12, 38)
  fl:SetPoint("BOTTOMRIGHT", -12, 38)
  fl:SetHeight(1)
  f.players = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  f.players:SetPoint("BOTTOMLEFT", 16, 16)
  local close = UK.button(f, Tr("Close"), 90, 20, function() f:Hide() end)
  close:SetPoint("BOTTOMRIGHT", -14, 10)
  local done = UK.button(f, Tr("I shared this"), 120, 20, function() SH.Shared(); f:Hide() end)
  done:SetPoint("RIGHT", close, "LEFT", -8, 0)
  -- same red as the "Share data" button of the main window
  done.bg:SetColorTexture(0.45, 0.08, 0.08, 1)
  done:SetScript("OnLeave", function(self) self.bg:SetColorTexture(0.45, 0.08, 0.08, 1) end)
  done:SetScript("OnEnter", function(self) self.bg:SetColorTexture(0.60, 0.12, 0.12, 1) end)
  done.label:SetTextColor(1, 1, 1)
end

-- you posted the text: what you recorded so far counts as shared
function SH.Shared()
  local c = contrib()
  if c then c.sharedV, c.sharedDay = c.v, day() end
  OFA.Say(Tr("thanks for sharing! It goes into the next update for everyone."))
end

function SH.Show()
  if not f then build() end
  local txt = SH.Export()
  f.url.value = SH.URL
  f.url:SetText(SH.URL)
  f.data.value = txt
  f.data:SetText(txt)
  local st = SH.Stats()
  for _, sp in ipairs(STATS) do
    local e = f.stat[sp[1]]
    e[1]:SetText(e[2]())
    e[3]:SetText(st[sp[1]] or 0)
  end
  f.count:SetText(st.quests)
  f.sub:SetText(string.format(Tr("%d QUESTS RECORDED"), st.quests))
  f.players:SetText(string.format(Tr("Community data: %d players"), SH.Players()))
  local new = SH.NewFacts()
  if st.quests == 0 then
    f.status:SetText(Tr("Nothing recorded yet: play a little with the addon (accept, do and turn in quests), then share."))
  elseif new > 0 then
    f.status:SetText(string.format(Tr("%d new facts since you last shared."), new))
  else
    f.status:SetText(Tr("Nothing new since you last shared, but sharing again does no harm."))
  end
  f:Show()
  f.data:SetFocus()
  f.data:HighlightText()
  OFA.Say(string.format(Tr("export ready (%d characters): %d quest givers, %d turn-ins, %d objective spots, %d quests not offered, %d notes"),
    #txt, st.givers, st.turnins, st.spots, st.missing, st.notes))
  -- and to the SousouPath players you know, right away (in the game, no page needed)
  local n = OFA.Sync and OFA.Sync.PushNow() or 0
  if n > 0 then OFA.Say(string.format(Tr("sent in the game to %d SousouPath players you know"), n)) end
end

---------------------------------------------------------------- the reminder
function SH.Remind()
  if not (SousouPathDB and SousouPathDB.share ~= false and SousouPathDB.shareRemind ~= false) then return false end
  local c = contrib()
  if not c or SH.NewFacts() < REMIND_FACTS or (c.remindDay and day() - c.remindDay < REMIND_DAYS) then return false end
  c.remindDay = day()
  OFA.Say(string.format(Tr("you've recorded new quest facts since you last shared (%d). Sharing them improves everyone's routes."), SH.NewFacts())
    .. " |cff4fc3f7|Haddon:sousoupath:share|h[" .. Tr("Share it") .. "]|h|r |cff888888(/sp share remind off)|r")
  return true
end

-- the [Share it] link in the chat
function SH.OnLink(link)
  if type(link) == "string" and link == "addon:sousoupath:share" then SH.Show(); return true end
  return false
end
local orig = SetItemRef
if orig then
  SetItemRef = function(link, ...)
    if SH.OnLink(link) then return end
    return orig(link, ...)
  end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function()
  if C_Timer then C_Timer.After(40, function() pcall(SH.Remind) end) end
end)
