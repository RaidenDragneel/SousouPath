#!/usr/bin/env python3
"""Loads the addon with a simulated WoW API, fires events and commands: looks for Lua errors."""
import os, re, sys
from lupa.lua51 import LuaRuntime

root = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
lua = LuaRuntime(unpack_returned_tuples=True)
lua.execute(open(os.path.join(root, "tests", "wow_stub.lua"), encoding="utf-8").read())
_toc_meta = {m.group(1): m.group(2).strip() for m in (re.match(r"## (\w+): (.*)", l) for l in open(os.path.join(root, "SousouPath.toc"), encoding="utf-8")) if m}
lua.globals().TOC_META = lua.table_from(_toc_meta)
lua.execute("GetAddOnMetadata = function(addon, key) return TOC_META[key] end")
g = lua.globals()
lua.execute("OFA_NS = {}")
# globals the addon may create (saved variables, its namespace, frames by name, slash command): anything else is a leak
lua.execute("""
STUB_GLOBALS = {}
for k in pairs(_G) do STUB_GLOBALS[k] = true end
""")
files = [l.strip().replace("\\", "/") for l in open(os.path.join(root, "SousouPath.toc"), encoding="utf-8")
         if l.strip() and not l.startswith("#")]
loader = lua.eval("function(path, ns) local fn = assert(loadfile(path)); fn('SousouPath', ns) end")
for f in files:
    loader(os.path.join(root, f), g.OFA_NS)

errors = []
def run(label, code):
    try:
        lua.execute(code)
    except Exception as e:
        errors.append("%s: %s" % (label, e)); print("ERROR", label, e)
def out():
    for line in g.PRINTED().values(): print("   |", re.sub(r"\|c\w{8}|\|r", "", line)[:170])

run("ADDON_LOADED", "FIRE('ADDON_LOADED','SousouPath')")
run("test helper", """
-- shows in the box the stop where a quest's objectives are done (the box has no browsing: it is the stop you are on)
function SHOW_OBJECTIVE_STOP(qid)
  local q = SousouPath.Data.quests[qid]
  local o = q.O or q.P
  SousouPath.Guide.snap = { z = o.z, x = o.x, y = o.y, title = q.name, b = 1, keys = {},
    items = { { kind = 'objective', q = qid, z = o.z, x = o.x, y = o.y } } }
  SousouPath.UI.Refresh()
end
""")
run("PLAYER_LOGIN", "FIRE('PLAYER_LOGIN')")
run("wizard on first start", "assert(SousouPathWizard and SousouPathWizard.shown, 'the wizard does not start on first login')")
out()
run("tick", "TICK(0.1)")
for cmd in ["", "plan", "where", "debug", "zones", "zone elwynn westfall", "zone add redridge", "zone remove westfall",
            "elite on", "elite off", "dungeon", "skip", "unskip",
            "replan", "config", "config", "show", "hide", "show", "lock", "lock", "arrow reset", "arrow off", "arrow on", "arrow", "help", "bogus"]:
    run("/sp " + cmd, "SlashCmdList.SOUSOUPATH(%r)" % cmd)
    if cmd in ("plan", "where", "debug", "zones", "dungeon", "skip"):
        print("/sp", cmd); out()
    else:
        g.PRINTED()
# game events with quests in the log and a different level
run("log", "STATE.log = {{questID=7,title='Kobold Camp Cleanup',isHeader=false,done=false},{questID=99999,title='Unknown',isHeader=false,done=true}}; STATE.completed={[783]=true}")
for ev in ["QUEST_ACCEPTED", "QUEST_LOG_UPDATE", "QUEST_TURNED_IN", "PLAYER_LEVEL_UP", "ZONE_CHANGED_NEW_AREA"]:
    run(ev, "FIRE(%r)" % ev)
run("tick2", "TICK(0.1)")
run("outside zones", "STATE.mapID = 1453; FIRE('ZONE_CHANGED_NEW_AREA'); TICK(0.1)")
run("unknown map", "STATE.mapID = 9999; FIRE('ZONE_CHANGED_NEW_AREA'); TICK(0.1)")
run("lv 18 dungeon", "STATE.mapID=1436; STATE.level=18; STATE.log={}; STATE.completed={}; SlashCmdList.SOUSOUPATH('zone westfall redridge'); SlashCmdList.SOUSOUPATH('plan'); SlashCmdList.SOUSOUPATH('dungeon')")
out()
for tab in ["route", "completed", "zones", "dungeons", "options"]:
    run("tab " + tab, "SousouPath.Window.Toggle(%r)" % tab)
run("mouse wheel", "for _, f in ipairs(frames) do if f.scripts.OnMouseWheel then f.scripts.OnMouseWheel(f, -1); f.scripts.OnMouseWheel(f, 1) end end")
run("hover/click", """
for _, f in ipairs(frames) do
  if f.scripts.OnEnter then f.scripts.OnEnter(f) end
  if f.scripts.OnLeave then f.scripts.OnLeave(f) end
end
for _, f in ipairs(frames) do if f.scripts.OnClick then f.scripts.OnClick(f) end end
SousouPath.Window.Refresh()
-- clicking everything also changed the language of the texts (language picker): back to English for the tests
SousouPathDB.lang = nil; SousouPath.ApplyLanguage()
""")
run("slash window", "SlashCmdList.SOUSOUPATH(''); SlashCmdList.SOUSOUPATH(''); SlashCmdList.SOUSOUPATH('config')")
run("wizard", """
local W = SousouPath.Wizard
local Path = SousouPath.ZonePicker.Path
local h = Path(1, 'A')
assert(h[12] and h[44] and not h[14] and not h[1] and not h[141], 'human path: Elwynn, Redridge; no Durotar, Dun Morogh or Teldrassil')
local d = Path(3, 'A')
assert(d[1] and not d[12] and not d[141], 'dwarf path: Dun Morogh, no other starts')
local o = Path(2, 'H')
assert(o[14] and o[17] and not o[12], 'orc path: Durotar, Barrens')
local n = Path(4, 'A')
assert(n[141] and n[148] and n[331], 'night elf path: Teldrassil, Darkshore, Ashenvale')
local h45 = Path(1, 'A', 45)
for a in pairs(h45) do assert(SousouPath.Zones[a].max >= 45, 'zone below level 45 in the path') end
assert(next(h45), 'level 45 path not empty')
SousouPathDB.wizardDone = nil
W.Open()
for i = 1, 4 do W.Go(i) end
W.Finish()
assert(SousouPathDB.wizardDone == true, 'wizard not marked as done')
assert(next(SousouPathDB.zones), 'zones not applied')
""")
run("race id (with and without the numeric id), Skyborne", """
local OFA = SousouPath
local function cnt(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end
local cases = { {1,'Human'}, {2,'Orc'}, {3,'Dwarf'}, {4,'NightElf'}, {5,'Scourge'}, {6,'Tauren'}, {7,'Gnome'}, {8,'Troll'} }
for _, noId in ipairs({ false, true }) do
  STATE.noRaceId = noId
  for _, c in ipairs(cases) do
    STATE.race, STATE.raceToken = c[1], nil
    assert(OFA.RaceID() == c[1], 'race id for ' .. c[2] .. ': ' .. tostring(OFA.RaceID()))
  end
end
STATE.noRaceId = nil
-- a night elf at level 8: the computed path (the zones its route uses), not every Alliance zone
STATE.race = 4
local n = cnt(OFA.ZonePicker.Path(OFA.RaceID(), 'A', 8))
local all = 0
for _, z in ipairs(OFA.ZoneList('A')) do all = all + 1 end
assert(n > 10 and n < all, 'night elf recommended path should be the computed one, got ' .. n .. ' of ' .. all .. ' zones')
assert(OFA.RaceBit(OFA.RaceID(), 'A') == 2 ^ 3, 'night elf race bit')
-- unknown token (new Forever race): falls back, no error
STATE.raceToken = 'Skyborne'
assert(OFA.RaceID() == 95, 'skyborne race id: ' .. tostring(OFA.RaceID()))
local function inList(a) for _, z in ipairs(OFA.ZoneList('A')) do if z.area == a then return true end end end
assert(inList(16593), 'Zephras Isle offered to a skyborne')
-- Skyborne: its computed path, per faction (Zephras Isle, no other race's starting zone)
local sa = OFA.ZonePicker.Path(OFA.RaceID(), 'A', 8)
assert(cnt(sa) > 10 and sa[16593] and sa[148] and not sa[12] and not sa[141], 'skyborne alliance path: ' .. cnt(sa) .. ' zones')
local sh = OFA.ZonePicker.Path(OFA.RaceID(), 'H', 8)
assert(cnt(sh) > 10 and sh[16593] and sh[17] and not sh[14] and not sh[148], 'skyborne horde path: ' .. cnt(sh) .. ' zones')
STATE.raceToken = nil; STATE.race = 1
assert(not inList(16593), 'Zephras Isle must not be offered to a human')
STATE.raceToken, STATE.race = nil, 1
""")
run("wizard: warning for another race's starting zone", """
local W = SousouPath.Wizard
STATE.race, STATE.raceToken = nil, 'Skyborne'
SousouPathDB.wizardDone = nil
W.Open(); W.Go(2)
local ch = W.Choice()
ch.zones = { [16593] = true, [40] = true }
W.RefreshZones()
local t = SousouPathWizard and select(2, pcall(function() return nil end))
local found = false
for _, fr in ipairs(frames) do if type(fr.text) == 'string' and fr.text:find('Teldrassil is the Night Elf starting zone') then found = true end end
assert(not found, 'no warning without a foreign start zone')
ch.zones[141] = true
W.RefreshZones()
for _, fr in ipairs(frames) do if type(fr.text) == 'string' and fr.text:find('Teldrassil is the Night Elf starting zone') then found = true end end
assert(found, 'warning for Teldrassil picked by a Skyborne')
local own = SousouPath.ZonePicker.ForeignStarts({ [16593] = true }, 95)
assert(#own == 0, 'Zephras Isle is the Skyborne own start')
local dw = SousouPath.ZonePicker.ForeignStarts({ [1] = true }, 7)
assert(#dw == 0, 'Dun Morogh is a Gnome start too')
W.Finish()
STATE.race, STATE.raceToken = 1, nil
""")
run("wizard closed without applying, and the intro movie of a new character", """
SousouPathDB.wizardDone = nil
SousouPath.Wizard.Open()
SousouPathWizard:Hide()
assert(not SousouPathDB.wizardDone, 'closed with Escape: it comes back at the next login')
-- a new character: the intro movie plays, the wizard waits for its end (the Escape that skips it would close it)
InCinematic = function() return true end
SousouPath.OpenWizardSoon()
assert(not SousouPathWizard:IsShown(), 'not during the movie')
InCinematic = nil
FIRE('CINEMATIC_STOP')
assert(SousouPathWizard:IsShown(), 'opened after the movie')
SousouPathWizard:Hide()
SousouPathDB.wizardDone = true
""")
run("quest giver absent: never asked indoors", """
local OFA, A = SousouPath, SousouPath.Availability
assert(A and A.Tick, 'availability loaded')
IsIndoors = function() return true end
local shown = 0
local old = StaticPopup_Show
StaticPopup_Show = function() shown = shown + 1 end
for t = 1, 40 do A.Tick(1000 + t) end
assert(shown == 0, 'indoors: no popup')
StaticPopup_Show = old
IsIndoors = nil
""")
run("menu addons", """
assert(STATE_CAT and STATE_CAT.name == 'SousouPath', 'panel not registered')
SlashCmdList.SOUSOUPATH('menu')
assert(STATE_OPENED == 42, 'OpenToCategory not called')
STATE_CAT.scripts.OnShow(STATE_CAT)
for _, f in ipairs(frames) do if f.scripts.OnClick then f.scripts.OnClick(f) end end
SousouPathDB.lang = nil; SousouPath.ApplyLanguage()      -- the language picker was clicked too
""")
run("menu legacy", """
Settings = nil
InterfaceOptions_AddCategory = function(p) LEGACY = p end
InterfaceOptionsFrame_OpenToCategory = function(p) LEGACY_OPEN = p end
SousouPath.BlizzOptions.Open()
""")
run("minimap", """
local b = SousouPathMinimapButton
assert(b, 'button not created')
b.scripts.OnEnter(b); b.scripts.OnLeave(b)
SHIFT = false
SousouPath.Window.Toggle('options'); SousouPathWindow:Hide()
b.scripts.OnClick(b, 'RightButton')
assert(SousouPathWindow.shown, 'right-click must open the window')
SousouPathWindow:Hide()
SHIFT = true
b.scripts.OnClick(b, 'RightButton')
assert(SousouPathWindow.shown, 'shift+right-click must open the route')
SHIFT = false
b.scripts.OnClick(b, 'LeftButton')
local before = SousouPathDB.minimap.angle
b.scripts.OnDragStart(b)
b.scripts.OnUpdate(b)
b.scripts.OnDragStop(b)
assert(SousouPathDB.minimap.angle ~= before, 'angle not updated by dragging')
assert(type(SousouPathDB.minimap.angle) == 'number')
SlashCmdList.SOUSOUPATH('minimap off'); assert(not b.shown, 'button not hidden')
SlashCmdList.SOUSOUPATH('minimap on'); assert(b.shown, 'button not shown')
""")
run("map+minimap pins", """
STATE.level = 5; STATE.log = {}; STATE.completed = {}; STATE.mapID = 1429; STATE.x = 0.42; STATE.y = 0.65
SlashCmdList.SOUSOUPATH('pins on')
SousouPathDB.zones = {[12] = true}
SousouPath.Guide.snap = nil
SousouPath.Recompute()
SousouPath.MapPins.Refresh()
local st = SousouPath.MapPins.Stats()
assert(st.hooked, 'world map not hooked: ' .. tostring(st.err))
assert(st.pins > 0, 'no pins computed')
assert(st.world > 0, 'no pins on the world map')
local zs = {}
for _, stp in ipairs(SousouPath.Guide.List()) do zs[#zs + 1] = tostring(stp.z) end
local pp = SousouPath.GetPlayerPos()
assert(st.dashes and st.dashes > 0, 'dashed route not drawn on the map: ' .. tostring(st.routeErr) .. ' stops=' .. table.concat(zs, ',') .. ' pos=' .. tostring(pp and pp.z) .. ' route=' .. tostring(SousouPathDB.pins.route))
local b = SousouPath.MapPins.FirstButton()
b.scripts.OnEnter(b); b.scripts.OnClick(b); b.scripts.OnLeave(b)
-- periodic updates (map scale + minimap), also with a rotated minimap
for _, f in ipairs(frames) do if f.scripts.OnUpdate then f.scripts.OnUpdate(f, 0.5) end end
STATE.rotate = true
for _, f in ipairs(frames) do if f.scripts.OnUpdate then f.scripts.OnUpdate(f, 0.5) end end
STATE.rotate = false
SlashCmdList.SOUSOUPATH('pins debug')
SlashCmdList.SOUSOUPATH('pins map'); SlashCmdList.SOUSOUPATH('pins map')
SlashCmdList.SOUSOUPATH('pins minimap'); SlashCmdList.SOUSOUPATH('pins minimap')
SlashCmdList.SOUSOUPATH('pins off')
assert(SousouPath.MapPins.Stats().world == 0, 'pins not hidden with pins off')
SlashCmdList.SOUSOUPATH('pins on')
assert(SousouPath.MapPins.Stats().world > 0, 'pins not back with pins on')
-- unknown zone: no pins and no errors
WorldMapFrame.GetMapID = function() return 9999 end
SousouPath.MapPins.RefreshWorld()
assert(SousouPath.MapPins.Stats().world == 0)
WorldMapFrame.GetMapID = function() return 1429 end
""")
out()
run("guide box: stop, ticks and counters", """
SlashCmdList.SOUSOUPATH('style A')
local function txt() return SousouPath.UI.VisibleText() end
STATE.level = 3; STATE.mapID = 1429; STATE.x = 0.48; STATE.y = 0.42
STATE.completed = {[783] = true}; STATE.log = {}; STATE.objectives = {}
SousouPath.Guide.snap = nil
FIRE('QUEST_ACCEPTED')
local t1 = txt()
assert(t1:find('Accept') and t1:find('Talk to'), 'expected a stop with quests to pick up: ' .. t1)
assert(SousouPathFrame.counter == nil and SousouPathFrame.nextB == nil, 'no stop counter in the box')
assert(SousouPathFrame.title.text:find('Elwynn Forest'), 'zone title: ' .. tostring(SousouPathFrame.title.text))
-- quest picked up with a counter
STATE.log = {{questID=7,title='K',isHeader=false,done=false}}
STATE.objectives = {[7] = {{text='Kobold Vermin slain: 3/10', type='monster', finished=false, numFulfilled=3, numRequired=10}}}
FIRE('QUEST_ACCEPTED')
-- the accepted quest and its counter are visible right away, on the stop shown (no browsing)
local t0 = txt():gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', '')
assert(t0:find('3/10'), 'accepted quest with its counter must be visible without browsing: ' .. t0)
print('   box with an accepted quest: ' .. (t0:find('IN YOUR QUEST LOG') and 'quest log section' or 'quest in the current stop'))
-- icon circles (20 px) never touch: every row with a circle is at least 24 px tall
for _, h in ipairs(SousouPath.UI.CircleRowHeights()) do assert(h >= 24, 'row with an icon circle too short: ' .. h) end
assert(#SousouPath.UI.CircleRowHeights() > 0, 'expected rows with icon circles in style A')
-- the stop where the objective is done
SHOW_OBJECTIVE_STOP(7)
local t2 = txt()
local plain = t2:gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', '')
assert(plain:find('3/10') and plain:find('Kill Kobold Vermin'), 'expected objective with counter: ' .. plain)
assert(not t2:find('slain'), 'kill objectives must not repeat "slain": ' .. t2)
SousouPath.Guide.snap = nil; SousouPath.Recompute()
-- light refresh: only the counter changes, the route is not recomputed
local before = SousouPath.recomputes
STATE.objectives = {[7] = {{text='Kobold Vermin slain: 4/10', type='monster', finished=false, numFulfilled=4, numRequired=10}}}
FIRE('QUEST_LOG_UPDATE')
assert(SousouPath.recomputes == before, 'a counter must not recompute the route')
-- quest complete: the log changes state, the route is recomputed
STATE.log = {{questID=7,title='K',isHeader=false,done=true}}
STATE.objectives = {}
FIRE('QUEST_LOG_UPDATE')
assert(SousouPath.recomputes > before, 'a completed quest must recompute the route')
local t3 = txt()
assert(t3:find('Turn in') or t3:find('turn in'), 'expected a turn-in: ' .. t3)
-- navigation, skip, services menu, collapse
SousouPathFrame.more.scripts.OnClick(SousouPathFrame.more)
assert(SousouPathMenu and SousouPathMenu.shown, 'menu not opened')
local clicked = 0
for _, fr in ipairs(frames) do
  if fr.t and fr.scripts.OnClick and fr.t.text == 'Innkeeper' then fr.scripts.OnClick(fr); clicked = clicked + 1 end
end
assert(clicked == 1, 'Innkeeper entry not found')
local d = SousouPath.Arrow.GetDetour()
assert(d and d.kind == 'innkeeper', 'expected a detour to the innkeeper')
assert(txt():find('Detour') or txt():find(d.name), 'detour banner in the box: ' .. txt())
SousouPath.Arrow.Detour(nil)
SousouPathFrame.head.scripts.OnClick(SousouPathFrame.head)
assert(SousouPathFrame.collapsed, 'box not collapsed')
SousouPathFrame.head.scripts.OnClick(SousouPathFrame.head)
SlashCmdList.SOUSOUPATH('skip'); SlashCmdList.SOUSOUPATH('unskip')
-- arrow: tick in and out of the zone, click for the next spot
for _, fr in ipairs(frames) do if fr == SousouPathArrow then fr.scripts.OnUpdate(fr, 0.1); fr.scripts.OnClick(fr) end end
STATE.mapID = 1436; SousouPathArrow.scripts.OnUpdate(SousouPathArrow, 0.1); STATE.mapID = 1429
-- time passing and XP: real pace (once the route is built: while it is being rebuilt the box says so)
assert(not SousouPath.Route.building or SousouPathFrame.info.text:find('Recalculating'), 'a running rebuild must be shown')
SousouPath.Route.Finish(); SousouPath.Recompute()
STATE.xp = 100; FIRE('PLAYER_XP_UPDATE'); NOW = NOW + 400; STATE.xp = 600; FIRE('PLAYER_XP_UPDATE')
SousouPathFrame.scripts.OnUpdate(SousouPathFrame, 1.1)
assert(SousouPathFrame.info.text:find('XP/h'), 'expected XP/h pace: ' .. tostring(SousouPathFrame.info.text))
STATE.log = {}
STATE.completed = {[783] = true, [7] = true}
FIRE('QUEST_TURNED_IN')
""")
run("box styles A/B/C", """
STATE.level = 3; STATE.completed = {[783]=true}
STATE.log = {{questID=7,title='K',isHeader=false,done=false}}
STATE.objectives = {[7] = {{text='Kobold Vermin slain: 4/10', type='monster', finished=false, numFulfilled=4, numRequired=10}}}
FIRE('QUEST_LOG_UPDATE')
for _, k in ipairs({'B', 'C', 'A'}) do
  SlashCmdList.SOUSOUPATH('style ' .. k)
  assert(SousouPathDB.skin == k, 'style not saved: ' .. k)
  SHOW_OBJECTIVE_STOP(7)
  local t = SousouPath.UI.VisibleText():gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', '')
  assert(t:find('4/10'), 'counter visible in style ' .. k .. ': ' .. t)
  SousouPath.Guide.snap = nil; SousouPath.Recompute()
end
SlashCmdList.SOUSOUPATH('style Z')
assert(SousouPathDB.skin == 'A', 'an unknown style must not change it')
SousouPath.Window.Toggle('options'); SousouPath.Window.Refresh()
STATE.log = {}; STATE.completed = {[783] = true, [7] = true}
FIRE('QUEST_TURNED_IN')
""")
run("option switches", """
SousouPath.Window.Toggle('options')
local before = SousouPathDB.allowElite and true or false
local sw
for _, f in ipairs(frames) do
  if f.sw and f.label and f.label.text == 'Group elite quests' and f.shown ~= false then sw = f; break end
end
assert(sw, 'option row with switch not found')
sw.scripts.OnClick(sw)
assert((SousouPathDB.allowElite and true or false) ~= before, 'switch did not toggle the option')
for i = 1, 20 do if sw.sw.scripts.OnUpdate then sw.sw.scripts.OnUpdate(sw.sw, 0.016) end end
assert(sw.sw.pos == sw.sw.target, 'switch animation did not finish')
sw.scripts.OnClick(sw)
for i = 1, 20 do if sw.sw.scripts.OnUpdate then sw.sw.scripts.OnUpdate(sw.sw, 0.016) end end
assert((SousouPathDB.allowElite and true or false) == before, 'switch did not toggle back')
""")
run("wizard: route preview with spinner", """
local W = SousouPath.Wizard
STATE.level = 1; STATE.mapID = 1429; STATE.log = {}; STATE.completed = {}
W.Open()
W.Go(4)
local frames0 = {}
local drv
for _, f in ipairs(frames) do if f.scripts.OnUpdate and f ~= SousouPathFrame and f ~= SousouPathArrow then frames0[#frames0 + 1] = f end end
for i = 1, 5000 do
  for _, f in ipairs(frames0) do f.scripts.OnUpdate(f, 0.05) end
  if W.LastSummary() then break end
end
local sm = W.LastSummary()
assert(sm, 'the preview did not finish')
assert(sm.reached and sm.quests > 300, 'preview totals: ' .. tostring(sm.toLevel) .. ' ' .. tostring(sm.quests))
W.Go(3); W.Go(4); W.Go(1)
W.Finish()
""")
run("box: dungeon step", """
SlashCmdList.SOUSOUPATH('style A')
STATE.level = 18; STATE.mapID = 1436
STATE.log = {{questID=214,title='Red Silk Bandanas',isHeader=false,done=false},{questID=166,title='The Defias Brotherhood',isHeader=false,done=false}}
STATE.objectives = {[214] = {{text='Red Silk Bandana: 3/10', type='item', finished=false, numFulfilled=3, numRequired=10}},
  [166] = {{text='Head of VanCleef: 0/1', type='item', finished=false, numFulfilled=0, numRequired=1}}}
FIRE('QUEST_LOG_UPDATE')
local G = SousouPath.Guide
G.snap = { z = 40, x = 42, y = 72, title = 'The Deadmines', b = 1, keys = {},
  items = { { kind = 'dungeon', inst = 'thedeadmines', name = 'The Deadmines', quests = { 214, 166, 92753 }, z = 40, x = 42, y = 72 } } }
-- (no stop browsing)
SousouPath.UI.Refresh()
local t = SousouPath.UI.VisibleText():gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', '')
assert(t:find('Enter The Deadmines'), 'dungeon header: ' .. t)
assert(t:find('Collect Red Silk Bandana  3/10'), 'dungeon objective with counter: ' .. t)
assert(t:find('Head of VanCleef'), 'second quest objective: ' .. t)
assert(t:find('Pick up'), 'quest not in the log must say pick up first: ' .. t)
STATE.log = {}; STATE.objectives = {}; G.snap = nil
STATE.level = 3; STATE.mapID = 1429; STATE.completed = {[783] = true, [7] = true}
FIRE('QUEST_LOG_UPDATE')
""")
run("minimap: current objective at the edge, box distance to the nearest spot", """
SlashCmdList.SOUSOUPATH('style A'); SlashCmdList.SOUSOUPATH('pins on')
STATE.level = 3; STATE.mapID = 1429; STATE.completed = {[783] = true}
STATE.log = {{questID=7,title='K',isHeader=false,done=false}}
STATE.objectives = {[7] = {{text='Kobold Vermin slain: 2/10', type='monster', finished=false, numFulfilled=2, numRequired=10}}}
FIRE('QUEST_LOG_UPDATE')
local G = SousouPath.Guide
local q = SousouPath.Data.quests[7]
G.snap = { z = 12, x = q.O.x, y = q.O.y, title = 'Kobold Vermin', b = 1, keys = {}, items = { { kind = 'objective', q = 7, z = 12, x = q.O.x, y = q.O.y } } }
-- (no stop browsing)
-- far from the kobolds: the pin is at the edge of the minimap, half transparent
STATE.x, STATE.y = 0.30, 0.80
SousouPath.MapPins.MiniTick()
local pins, n = SousouPath.MapPins.MiniPins()
local edge = false
for i = 1, n do if pins[i].data and pins[i].data.icon == 'objective' and pins[i].alpha == 0.6 then edge = true end end
assert(edge, 'current objective far away must stay at the edge of the minimap')
-- standing on a kobold spot: the box says you are in the area
local sp = q.o[1].p[1]
STATE.x, STATE.y = sp[1] / 100, sp[2] / 100
SousouPath.UI.Refresh()
local t = SousouPath.UI.VisibleText()
SousouPath.MapPins.MiniTick()
pins, n = SousouPath.MapPins.MiniPins()
local near = false
for i = 1, n do if pins[i].data and pins[i].data.icon == 'objective' and pins[i].alpha == 1 then near = true end end
assert(near, 'objective pin on the minimap when you are in the area')
G.snap = nil; STATE.log = {}; STATE.objectives = {}; STATE.completed = {[783] = true, [7] = true}; STATE.x, STATE.y = 0.48, 0.42
FIRE('QUEST_LOG_UPDATE')
""")
run("new character: own wizard and zones; level 57: no old zones", """
-- first character: wizard done, zones chosen
SousouPathDB.wizardDone = true
SousouPathDB.zones = { [12] = true, [40] = true }
assert(SousouPathCharDB.wizardDone == true and SousouPathCharDB.zones[12], 'per-character data must live in SousouPathCharDB')
assert(rawget(SousouPathDB, 'zones') == nil, 'zones must not be saved per account')
-- log in with another character (new per-character table)
SousouPathCharDB = {}
assert(SousouPathDB.wizardDone == nil, 'a new character must not inherit the wizard of another one')
if SousouPathWizard then SousouPathWizard:Hide() end
SousouPathDB.wizardDone = nil
STATE.level = 57; STATE.mapID = 1429
FIRE('PLAYER_LOGIN')
assert(SousouPathWizard and SousouPathWizard.shown, 'the wizard must start on a new character')
local W = SousouPath.Wizard
W.Go(2)
local b = W.Banners()
assert(not (b.banners[12] and b.banners[12].shown), 'Elwynn must not be offered at level 57')
assert(not (b.banners[440] and b.banners[440].shown), 'Tanaris (40-50) must not be offered at level 57')
assert((b.hidden or 0) > 10, 'old zones hidden: ' .. tostring(b.hidden))
for a in pairs(W.Choice().zones) do
  assert(SousouPath.Zones[a].max >= 57, 'zone below level 57 preselected: ' .. SousouPath.Zones[a].name)
end
assert(next(W.Choice().zones), 'some zones preselected at 57')
W.Finish()
STATE.level = 3; STATE.completed = {[783] = true, [7] = true}
FIRE('QUEST_LOG_UPDATE')
""")
run("quest log almost full: old quests to abandon", """
SlashCmdList.SOUSOUPATH('style A')
STATE.level = 30; STATE.mapID = 1437; STATE.completed = {}
local log, n = {}, 0
for id, q in pairs(SousouPath.Data.quests) do
  if n < 19 and q.lvl and q.lvl <= 12 and q.P and q.P.z == 12 and not q.classes and not q.inst then
    n = n + 1; log[#log + 1] = { questID = id, title = q.name, isHeader = false, done = false }
  end
end
STATE.log = log
FIRE('QUEST_LOG_UPDATE'); SousouPath.Recompute()
SousouPath.Guide.browse = 0
SousouPath.UI.Refresh()
local t = SousouPath.UI.VisibleText()
-- the route itself says which grey quests to abandon (the generic warning only when it has none coming)
assert(t:find('Quest log full: abandon') or t:find('Quest log 19/20'), 'log warning expected: ' .. t)
assert(not (t:find('Quest log full: abandon') and t:find('Quest log 19/20')), 'one instruction, not two: ' .. t)
local old = SousouPath.UI.OldQuests(SousouPath.ctx, SousouPath.plan)
assert(#old >= 10, 'old grey quests to abandon: ' .. #old)
STATE.level = 3; STATE.mapID = 1429; STATE.log = {}; STATE.completed = {[783] = true, [7] = true}
FIRE('QUEST_LOG_UPDATE')
""")
run("window: states and completed", """
SousouPath.Window.Toggle('route')
local found = {}
for _, f in ipairs(frames) do
  if f.status and f.quest and f.shown and f.status.text ~= '' then found[f.status.text] = true end
end
assert(found['To pick up'], 'To pick up state missing')
local before = SousouPath.QuestList.Completed(SousouPath.ctx)
local has7 = false
for _, r in ipairs(before) do if r.id == 7 then has7 = true end end
assert(has7, 'turned-in quest not in Completed')
for _, r in ipairs((SousouPath.QuestList.Build(SousouPath.ctx, SousouPath.plan))) do assert(r.id ~= 7, 'turned-in quest still in the list') end
SousouPath.Window.SelectTab('completed')
""")
run("wizard: zone banners and accordion", """
STATE.level = 3
SousouPathDB.wizardDone = nil
SousouPathDB.zones = {}
local W = SousouPath.Wizard
W.Open(); W.Go(2)
local b = W.Banners()
assert(b, 'banners not created')
assert(not b.collapsed[1], 'group 1-20 must be open for a level 3')
assert(OFA_NS.ZoneBand(OFA_NS.Zones[331]) == 2, 'Ashenvale in the 20-30 band')
assert(b.collapsed[2] and b.collapsed[3] and b.collapsed[4], 'the other groups must be collapsed')
assert(b.banners[12], 'Elwynn banner missing')
assert(not b.banners[10] or not b.banners[10].shown, 'Duskwood (group 20-30, collapsed) must be hidden')
-- the recommended 1-60 path is already selected (human: Elwynn, Redridge, ...); several zones can be removed/re-added
assert(W.Choice().zones[12] and W.Choice().zones[44] and W.Choice().zones[11], 'recommended path not preselected')
local elw, wf = b.banners[12], b.banners[148]
assert(elw and wf, 'Elwynn/Darkshore banners missing')
elw.scripts.OnClick(elw)
wf.scripts.OnClick(wf)
assert(not W.Choice().zones[12] and not W.Choice().zones[148], 'multiple deselection failed')
wf.scripts.OnClick(wf)
assert(W.Choice().zones[148], 'Darkshore not reselected')
-- open the 20-30 group
local h2 = b.headers[2]
h2.scripts.OnClick(h2)
assert(not b.collapsed[2], 'accordion not opened')
assert(b.banners[10], 'Duskwood must have its banner after opening the group')
assert(b.banners[331], 'Ashenvale (20-30 band) must have its banner')
-- scroll down: now Duskwood must become visible
for i = 1, 20 do b.frame.scripts.OnMouseWheel(b.frame, -1) end
assert(b.banners[10].shown, 'Duskwood not visible after scrolling')
for i = 1, 20 do b.frame.scripts.OnMouseWheel(b.frame, 1) end
-- collapse again
h2.scripts.OnClick(h2)
assert(b.collapsed[2], 'accordion not collapsed again')
-- scorrimento
local vp = b.frame
vp.scripts.OnMouseWheel(vp, -1); vp.scripts.OnMouseWheel(vp, 1)
W.Finish()
assert(SousouPathDB.zones[148] and not SousouPathDB.zones[12], 'zones not applied by the wizard')
assert(SousouPathDB.dungeons == true, 'dungeons must be on by default')
""")
run("window: Stops and By zone views", """
STATE.level = 3; STATE.log = {{questID=7,title='K',isHeader=false,done=false}}; STATE.completed = {[783]=true}
FIRE('QUEST_LOG_UPDATE')
local W = SousouPath.Window
W.SelectTab('route')
for _, v in ipairs({'stops', 'zones', 'stops'}) do
  SousouPathDB.view = v
  W.Refresh()
end
local hinted = false
for _, f in ipairs(frames) do
  if f.q and f.shown and f.scripts.OnEnter then
    SHIFT = true; f.scripts.OnEnter(f); f.scripts.OnLeave(f); SHIFT = false
    hinted = true
  end
end
assert(hinted, 'no window row with hints')
STATE.log = {}; STATE.completed = {[783] = true, [7] = true}
FIRE('QUEST_LOG_UPDATE')
""")
run("real level from the log", """
STATE.level = 3; STATE.completed = {[783]=true}
STATE.log = {{questID=7,title='K',isHeader=false,done=false,level=9}}
STATE.objectives = {}
SousouPath.Guide.snap = nil
FIRE('QUEST_ACCEPTED')
local t = SousouPath.Pins.Tag(SousouPath.Data.quests[7], 3, SousouPath.Pins.Level(SousouPath.Data.quests[7], SousouPath.ctx))
assert(t == '[9]', 'the real level from the log must win: ' .. t)
STATE.log = {}
STATE.completed = {[783] = true, [7] = true}
FIRE('QUEST_TURNED_IN')
""")
run("fixed route: built once, followed, rebuilt only when needed", """
local OFA, Rt = SousouPath, SousouPath.Route
STATE.level = 1; STATE.mapID = 1429; STATE.x = 0.48; STATE.y = 0.42; STATE.race = 1
STATE.completed = {}; STATE.log = {}; STATE.objectives = {}
SousouPathDB.wizardDone = true
SousouPathDB.zones = OFA.ZonePicker.Path(1, 'A', 1)
SousouPathCharDB.route = nil; Rt.building = nil; Rt.rebuiltAt = nil; OFA.sessionSkip = {}
OFA.Guide.snap = nil
OFA.Recompute()
assert(Rt.building, 'no route: a build must start')
Rt.Finish(); OFA.Recompute()
local route = Rt.Get()
assert(route and #route.steps > 1000 and route.toLevel == 60, 'a whole 1-60 route: ' .. tostring(route and #route.steps) .. ' steps, to ' .. tostring(route and route.toLevel))
assert(OFA.plan.fromRoute, 'the box must follow the saved route')
print('   route: ' .. #route.steps .. ' steps, ~' .. math.floor(route.hours) .. ' h')
local s1 = OFA.plan.steps[1]
assert(s1 and s1.kind == 'pickup', 'first step: pick up')
-- follow it: accept the first quest -> it ticks, the route stays the same table, no rebuild
STATE.log = {{questID = s1.q, title = 'x', isHeader = false, done = false}}
FIRE('QUEST_ACCEPTED'); OFA.Recompute()
assert(Rt.Get() == route and not Rt.building, 'following the route must not rebuild it')
assert(OFA.plan.steps[1].q ~= s1.q or OFA.plan.steps[1].kind ~= 'pickup', 'the accepted quest is no longer the next step')
-- out of order: a quest of the route done elsewhere just ticks
local later
for i = 40, #route.steps do local r = route.steps[i]; if r[1] == 'turnin' then later = r[2]; break end end
STATE.completed = {[later] = true}
OFA.Recompute()
assert(Rt.Get() == route and not Rt.building, 'a step done out of order must not rebuild')
for _, st in ipairs(OFA.plan.steps) do assert(st.q ~= later, 'a completed quest is still in the view') end
-- time to the next level from the route
assert(#OFA.plan.events > 0 and OFA.Router.TimeToXP(OFA.plan, 1) ~= nil, 'time to level from the route')
-- /reload: only the saved variables stay -> same route, no rebuild
Rt.building = nil
OFA.Recompute()
assert(Rt.Get() == route and not Rt.building, 'after reload the saved route is used')
-- zones changed -> rebuild
SlashCmdList.SOUSOUPATH('zone add westfall')
assert(Rt.building, 'changing zones must rebuild the route')
Rt.Finish(); OFA.Recompute()
local route2 = Rt.Get()
assert(route2 ~= route and route2.sig == Rt.Signature(), 'new route for the new zones')
-- skip -> rebuild
SlashCmdList.SOUSOUPATH('skip')
assert(Rt.building, 'a skipped stop must rebuild the route')
Rt.Finish(); OFA.sessionSkip = {}; OFA.Recompute(); Rt.Finish(); OFA.Recompute()
-- far ahead of the route (leveled faster) -> rebuild, once per level
local exp = OFA.plan.steps[1].lvl
STATE.level = exp + 4
OFA.Recompute()
assert(Rt.building, 'far ahead of the route: rebuild')
Rt.Finish(); OFA.Recompute()
assert(not Rt.building, 'no rebuild loop after the rebuild')
-- /sp replan
SlashCmdList.SOUSOUPATH('replan')
assert(Rt.building, '/sp replan must rebuild')
Rt.Finish(); OFA.Recompute()
-- the Recalculate button in the window (open it on the Route tab)
SousouPath.Window.Toggle('route')
if not SousouPathWindow.shown then SousouPath.Window.Toggle('route') end
SousouPath.Window.Refresh()
local btn
for _, fr in ipairs(frames) do if fr.label and fr.label.text == 'Recalculate route' then btn = fr end end
assert(btn, 'Recalculate button missing')
-- the route list says what to do ("Kill", "Collect"...), never a generic "Complete" next to the Completed tab
local verbs = {}
for _, fr in ipairs(frames) do if fr.text == 'Complete' then verbs.complete = true end; if fr.text == 'Kill' or fr.text == 'Collect' then verbs.real = true end end
assert(not verbs.complete and verbs.real, 'route list objective verbs')
-- the window lists the whole route to 60, not just the next steps
local all = OFA.Route.View(OFA.ctx, nil, 100000)
assert(#OFA.QuestList.Stops(OFA.ctx, all) > 500 and #all.steps > #OFA.plan.steps, 'the window must list the whole route')
-- ... grouped by level in an accordion: the current level open, the others closed; a click opens / closes one
SousouPath.Window.Refresh()
local function heads()
  local list, open = {}, 0
  for _, fr in ipairs(frames) do
    if fr.item and fr.item.level and fr.shown ~= false then
      list[#list + 1] = fr
      if fr.head.text:find('^%-') then open = open + 1 end
    end
  end
  return list, open
end
local h, open = heads()
assert(#h >= 1 and open == 1 and h[1].head.text:find('^%-'), 'the current level group is open')
h[1].scripts.OnClick(h[1])                 -- close it: now the level groups fit on screen, all closed
h, open = heads()
assert(#h >= 3 and open == 0, 'closed groups: ' .. #h .. ' heads, ' .. open .. ' open')
h[2].scripts.OnClick(h[2])
h, open = heads()
assert(open == 1, 'a click must open a level group')
btn.scripts.OnClick(btn)
assert(Rt.building, 'the Recalculate button must rebuild')
Rt.Finish()
STATE.level = 3; STATE.completed = {[783] = true}; STATE.log = {}
SousouPathCharDB.route = nil; Rt.building = nil; Rt.rebuiltAt = nil
OFA.Recompute(); Rt.Finish(); OFA.Recompute()
""")
run("wizard: the summary route is the route you follow", """
local OFA, Rt, W = SousouPath, SousouPath.Route, SousouPath.Wizard
STATE.level = 1; STATE.completed = {}; STATE.log = {}
SousouPathDB.wizardDone = nil
SousouPathCharDB.route = nil; Rt.building = nil
W.Open()
for i = 1, 4 do W.Go(i) end
for i = 1, 5000 do TICK(0.05); if W.LastSummary() then break end end
assert(W.LastSummary(), 'wizard summary not ready')
W.Finish()
local r = Rt.Get()
assert(r and #r.steps > 1000, 'the wizard route was not saved')
assert(r.sig == Rt.Signature(), 'saved route must match the choices')
assert(not Rt.building, 'no extra build after the wizard')
assert(OFA.plan.fromRoute, 'the box follows the wizard route')
STATE.level = 3; STATE.completed = {[783] = true}
SousouPathCharDB.route = nil; Rt.building = nil; Rt.rebuiltAt = nil
OFA.Recompute(); Rt.Finish(); OFA.Recompute()
""")
run("objective verbs follow the game, not the database order", """
local UI = SousouPath.UI
STATE.level = 3; STATE.completed = {[783] = true}
-- quest 7 in the database is a kill quest; the game lists an item objective first and a kill objective second
STATE.log = {{questID = 7, title = 'K', isHeader = false, done = false}}
STATE.objectives = {[7] = {
  {text = 'Ripe Stormapple: 5/10', type = 'item', finished = false, numFulfilled = 5, numRequired = 10},
  {text = 'Hungry Bandit slain: 1/5', type = 'monster', finished = false, numFulfilled = 1, numRequired = 5}}}
FIRE('QUEST_LOG_UPDATE'); SousouPath.Recompute()
local found = {}
SHOW_OBJECTIVE_STOP(7)
found.t = UI.VisibleText():gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', '')
SousouPath.Guide.snap = nil
assert(found.t, 'objective not shown')
assert(found.t:find('Collect Ripe Stormapple') and not found.t:find('Kill Ripe Stormapple'), 'item objective must say Collect: ' .. found.t)
assert(found.t:find('Kill Hungry Bandit') and not found.t:find('Collect Hungry Bandit'), 'kill objective must say Kill: ' .. found.t)
-- a game objective that is already an instruction gets no extra verb
STATE.objectives = {[7] = {{text = 'Carry Fillion Flamebreeze to safety: 0/1', type = 'monster', finished = false, numFulfilled = 0, numRequired = 1}}}
FIRE('QUEST_LOG_UPDATE'); SousouPath.Recompute()
SHOW_OBJECTIVE_STOP(7)
local tc = UI.VisibleText():gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', '')
assert(tc:find('Carry Fillion') and not tc:find('Kill Carry'), 'no verb before a game instruction: ' .. tc)
SousouPath.Guide.snap = nil
STATE.log = {}; STATE.objectives = {}; STATE.completed = {[783] = true, [7] = true}
FIRE('QUEST_LOG_UPDATE')
""")
run("quest item button: shown for the step's usable item, changed only out of combat", """
local OFA, UB = SousouPath, SousouPath.UseItem
STATE.level = 3; STATE.completed = {[783] = true}
STATE.log = {{questID = 7, title = 'K', isHeader = false, done = false}}
STATE.objectives = {[7] = {{text = 'Kobold Vermin slain: 3/10', type = 'monster', finished = false, numFulfilled = 3, numRequired = 10}}}
OFA.Data.useItems[7] = { 999001 }
STATE.items = { [999001] = 1 }; STATE.useSpell = {}
FIRE('QUEST_LOG_UPDATE'); OFA.Recompute()
assert(not UB.frame:IsShown(), 'no button for an item without a Use: effect')
STATE.useSpell = { [999001] = 'Smack' }
OFA.Recompute()
assert(UB.frame:IsShown() and UB.frame:GetAttribute('item') == 'item:999001', 'button for the usable quest item')
assert(UB.frame:GetAttribute('type') == 'item', 'secure item button')
assert(UB.frame:GetParent() ~= SousouPathFrame, 'the button must not be a child of the box')
-- in combat nothing protected changes; at the end of combat it does
STATE.combat = true
STATE.log = {{questID = 7, title = 'K', isHeader = false, done = true}}; STATE.objectives = {}
FIRE('QUEST_LOG_UPDATE'); OFA.Recompute()
assert(UB.frame:IsShown(), 'no Hide() in combat')
STATE.combat = false
FIRE('PLAYER_REGEN_ENABLED')
assert(not UB.frame:IsShown(), 'hidden after combat: the quest is complete')
-- option off
STATE.log = {{questID = 7, title = 'K', isHeader = false, done = false}}
SousouPathDB.useItem = false; FIRE('QUEST_LOG_UPDATE'); OFA.Recompute()
assert(not UB.frame:IsShown(), 'option off: no button')
SousouPathDB.useItem = true
OFA.Data.useItems[7] = nil; STATE.items = {}; STATE.useSpell = {}
STATE.log = {}; STATE.completed = {[783] = true, [7] = true}
FIRE('QUEST_LOG_UPDATE'); OFA.Recompute()
""")
run("hearthstone: set it at the inn, use it for the trip back", """
local OFA, Rt, UB = SousouPath, SousouPath.Route, SousouPath.UseItem
STATE.level = 2; STATE.mapID = 1429; STATE.x = 0.48; STATE.y = 0.42
STATE.completed = {[783] = true}
STATE.log = {{questID = 7, title = 'K', isHeader = false, done = false}}
STATE.objectives = {[7] = {{text = 'Kobold Vermin slain: 3/10', type = 'monster', finished = false, numFulfilled = 3, numRequired = 10}}}
STATE.items = { [6948] = 1 }; STATE.useSpell = { [6948] = 'Hearthstone' }
local bindLoc = 'Northshire'
GetBindLocation = function() return bindLoc end
SousouPathDB.wizardDone = true
local q = OFA.Data.quests[7]
local inn = { z = 12, x = 43.77, y = 65.80 }
SousouPathCharDB.route = { v = 2, sig = Rt.Signature(), level = 1, toLevel = 3, hours = 1, added = {}, steps = {
  { 'pickup', 7, q.P.z, q.P.x, q.P.y, 1, 1, 10 },
  { 'bind', nil, inn.z, inn.x, inn.y, 2, 1, 60, nil, 'Innkeeper Farley' },
  { 'objective', 7, (q.O or q.P).z, (q.O or q.P).x, (q.O or q.P).y, 2, 1, 600 },
  { 'hearth', nil, inn.z, inn.x, inn.y, 2, 1, 900, nil, 'Innkeeper Farley' },
  { 'turnin', 7, q.F.z, q.F.x, q.F.y, 2, 1, 1000, 450 },
} }
Rt.building = nil; Rt.rebuiltAt = nil; OFA.Guide.snap = nil
OFA.Recompute()
local function clean() return OFA.UI.VisibleText():gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', '') end
assert(not Rt.building, 'a valid route with inn steps must not be rebuilt')
assert(OFA.plan.steps[1].kind == 'bind', 'next step: set the stone, got ' .. tostring(OFA.plan.steps[1].kind))
local t = clean()
assert(t:find('Set your Hearthstone here') and t:find('Innkeeper Farley'), 'box: set the stone at the inn: ' .. t)
-- the game says the bind point changed -> the step ticks
bindLoc = 'Goldshire'
FIRE('CHAT_MSG_SYSTEM', 'Goldshire is now your home.'); OFA.Recompute()
assert(Rt.Get().travelDone and Rt.Get().travelDone[2], 'bind step marked done')
assert(OFA.plan.steps[1].kind == 'objective', 'after the bind: the objective')
-- objective done -> next: use the stone (button shows the hearthstone, no walking arrow)
STATE.log = {{questID = 7, title = 'K', isHeader = false, done = true}}; STATE.objectives = {}
FIRE('QUEST_LOG_UPDATE'); OFA.Guide.snap = nil; OFA.Recompute()
assert(OFA.plan.steps[1].kind == 'hearth', 'next step: hearth, got ' .. tostring(OFA.plan.steps[1].kind))
t = clean()
assert(t:find('Use your Hearthstone'), 'box: use the stone: ' .. t)
assert(UB.frame:IsShown() and UB.frame:GetAttribute('item') == 'item:6948', 'button: the hearthstone')
-- cast it -> ticked, next: the turn-in
FIRE('UNIT_SPELLCAST_SUCCEEDED', 'player', 'cast-1', 8690); OFA.Recompute()
assert(OFA.plan.steps[1].kind == 'turnin', 'after the hearth: turn in')
-- the route window lists the inn steps with their verbs
SousouPathCharDB.route.travelDone = nil
STATE.log = {{questID = 7, title = 'K', isHeader = false, done = false}}
FIRE('QUEST_LOG_UPDATE'); OFA.Recompute()
SousouPath.Window.Toggle('route'); if not SousouPathWindow.shown then SousouPath.Window.Toggle('route') end
SousouPath.Window.Refresh()
GetBindLocation = nil
STATE.items = {}; STATE.useSpell = {}
STATE.log = {}; STATE.completed = {[783] = true, [7] = true}
SousouPathCharDB.route = nil
FIRE('QUEST_LOG_UPDATE')
""")

run("full quest log: the route says which quest to abandon", """
local OFA, Rt = SousouPath, SousouPath.Route
STATE.level = 3; STATE.mapID = 1429; STATE.x = 0.48; STATE.y = 0.42
STATE.completed = {[783] = true}
STATE.log = {{questID = 7, title = 'K', isHeader = false, done = false}}
STATE.objectives = {}
SousouPathDB.wizardDone = true
local q = OFA.Data.quests[7]
SousouPathCharDB.route = { v = 2, sig = Rt.Signature(), level = 1, toLevel = 3, hours = 1, added = {}, steps = {
  { 'pickup', 7, q.P.z, q.P.x, q.P.y, 3, 1, 10 },
  { 'abandon', 7, 12, 48, 42, 3, 2, 20 },
  { 'pickup', 33, q.P.z, q.P.x, q.P.y, 3, 3, 40 },
} }
Rt.building = nil; Rt.rebuiltAt = nil; OFA.Guide.snap = nil
OFA.Recompute()
assert(OFA.plan.steps[1].kind == 'abandon', 'next step: abandon, got ' .. tostring(OFA.plan.steps[1].kind))
local t = OFA.UI.VisibleText():gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', '')
assert(t:find('Quest log full') and t:find('Abandon'), 'box: abandon: ' .. t)
-- abandoned: the step goes, and the quest is not planned again
STATE.log = {}
FIRE('QUEST_REMOVED'); OFA.Recompute()
assert(OFA.plan.steps[1].kind ~= 'abandon', 'abandon step done once the quest left the log')
assert(OFA.ctx.dropped[7], 'abandoned quest remembered')
SousouPathCharDB.route = nil
STATE.completed = {[783] = true, [7] = true}
FIRE('QUEST_LOG_UPDATE')
""")

run("known flight points: read at the flight master, used by the route", """
local OFA = SousouPath
SousouPathCharDB.flights = nil; SousouPathCharDB.flightsRead = nil
GetTaxiMapID = function() return 1415 end
C_TaxiMap = { GetAllTaxiNodes = function() return {
  { name = 'Sentinel Hill, Westfall', state = 1, position = { x = 0.40, y = 0.70 } },
  { name = 'Lakeshire, Redridge', state = 1, position = { x = 0.50, y = 0.72 } },
  { name = 'Booty Bay, Stranglethorn', state = 2, position = { x = 0.45, y = 0.90 } },
} end }
local oldAt = C_Map.GetMapInfoAtPosition
C_Map.GetMapInfoAtPosition = nil          -- the name after the comma is enough
FIRE('TAXIMAP_OPENED')
local f = SousouPathCharDB.flights or {}
assert(SousouPathCharDB.flightsRead and f[40] and f[44] and not f[33], 'flights read: Westfall and Redridge known, Booty Bay not')
-- by map position, when the game gives it
C_Map.GetMapInfoAtPosition = function(m, x, y) if y > 0.85 then return { mapID = 1434 } end return { mapID = 1436 } end
C_TaxiMap.GetAllTaxiNodes = function() return { { name = 'Booty Bay', state = 1, position = { x = 0.45, y = 0.90 } } } end
FIRE('TAXIMAP_OPENED')
assert(SousouPathCharDB.flights[33], 'flight by map position: Stranglethorn')
local ctx = OFA.BuildContext()
assert(ctx.known[40] and ctx.known[33], 'the route knows the flights read')
-- reminder: a flight the route you follow did not count on -> one line in the box; click = recalculate
STATE.level = 12; STATE.completed = {[783] = true}; STATE.log = {}
SousouPathDB.wizardDone = true
SousouPathCharDB.route = nil; OFA.Route.building = nil; OFA.Recompute(); OFA.Route.Finish(); OFA.Recompute()
local route = OFA.Route.Get()
assert(route and route.known, 'the route remembers the flights it counted on')
route.known[1] = nil
C_TaxiMap.GetAllTaxiNodes = function() return { { name = 'Kharanos, Dun Morogh', state = 1, position = { x = 0.4, y = 0.5 } } } end
C_Map.GetMapInfoAtPosition = nil
FIRE('TAXIMAP_OPENED')
assert(OFA.flightsNew and OFA.flightsNew[1] == 'Dun Morogh', 'reminder for a flight the route did not count on')
local t = OFA.UI.VisibleText()
assert(t:find('New flight points'), 'reminder in the box: ' .. t)
local row
for _, fr in ipairs(frames) do if fr.click then row = fr end end
assert(row, 'clickable reminder row')
row.scripts.OnClick(row)
assert(OFA.Route.building and not OFA.flightsNew, 'click: the route is recalculated')
OFA.Route.Finish(); OFA.Recompute()
-- the wizard banner: only when you probably know flights and the flight master is close
SousouPathCharDB.flightsRead = nil
STATE.level = 5; STATE.completed = {[783] = true}
assert(not OFA.Wizard.FlightsWorthIt(), 'a level 5 in its starting zone: no flight master banner')
STATE.level = 20
local fmOld = OFA.Services.flight
OFA.Services.flight = { { 12, 47, 43, 'Test Flightmaster', 'A' } }
assert(OFA.Wizard.FlightsWorthIt(), 'level 20 near a flight master: banner')
OFA.Services.flight = { { 1, 50, 50, 'Far Flightmaster', 'A' } }
assert(not OFA.Wizard.FlightsWorthIt(), 'flight master far away: no banner')
OFA.Services.flight = { { 12, 47, 43, 'Test Flightmaster', 'A' } }
OFA.Wizard.Open(); OFA.Wizard.Go(1)
local fb = false
for _, fr in ipairs(frames) do if type(fr.text) == 'string' and fr.text:find('nearest flight master') then fb = true end end
assert(fb, 'wizard banner: go to the nearest flight master')
FIRE('TAXIMAP_OPENED')
fb = false
for _, fr in ipairs(frames) do if type(fr.text) == 'string' and fr.text:find('Flight points read') then fb = true end end
assert(fb, 'wizard banner after reading the flights')
SousouPathWizard:Hide()
OFA.Services.flight = fmOld
C_Map.GetMapInfoAtPosition = oldAt; GetTaxiMapID = nil; C_TaxiMap = nil
SousouPathCharDB.flights = nil; SousouPathCharDB.flightsRead = nil
""")

run("flight point step on the first visit of a zone", """
local OFA, Rt = SousouPath, SousouPath.Route
STATE.level = 12; STATE.mapID = 1436; STATE.x = 0.56; STATE.y = 0.52
STATE.completed = {[783] = true}; STATE.log = {}; STATE.objectives = {}
SousouPathDB.wizardDone = true
SousouPathCharDB.flights = nil
local q = OFA.Data.quests[7]
SousouPathCharDB.route = { v = 2, sig = Rt.Signature(), level = 12, toLevel = 13, hours = 1, added = {}, known = {}, steps = {
  { 'flight', nil, 40, 56.55, 52.64, 12, 1, 30, nil, 'Thor' },
  { 'pickup', 7, q.P.z, q.P.x, q.P.y, 12, 2, 100 },
} }
Rt.building = nil; Rt.rebuiltAt = nil; OFA.Guide.snap = nil
OFA.Recompute()
assert(OFA.plan.steps[1].kind == 'flight', 'next step: unlock the flight point')
local t = OFA.UI.VisibleText():gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', '')
assert(t:find('Unlock the flight point') and t:find('Thor'), 'box: flight point: ' .. t)
-- talking to him opens the flight map: the point is read, the step is done
GetTaxiMapID = function() return 1415 end
C_TaxiMap = { GetAllTaxiNodes = function() return { { name = 'Sentinel Hill, Westfall', state = 0, position = { x = 0.4, y = 0.7 } } } end }
local oldAt = C_Map.GetMapInfoAtPosition; C_Map.GetMapInfoAtPosition = nil
FIRE('TAXIMAP_OPENED'); OFA.Recompute()
assert(OFA.plan.steps[1].kind == 'pickup', 'flight point unlocked: next step')
C_Map.GetMapInfoAtPosition = oldAt; GetTaxiMapID = nil; C_TaxiMap = nil
SousouPathCharDB.flights = nil; SousouPathCharDB.flightsRead = nil; SousouPathCharDB.route = nil; OFA.flightsNew = nil
STATE.mapID = 1429; STATE.x = 0.48; STATE.y = 0.42
""")

run("service stops: class trainer and merchant in the box, done when you talk to them", """
local OFA, Rt = SousouPath, SousouPath.Route
STATE.level = 12; STATE.mapID = 1436; STATE.x = 0.56; STATE.y = 0.52
STATE.completed = {[783] = true}; STATE.log = {}; STATE.objectives = {}
SousouPathDB.wizardDone = true
SousouPathCharDB.flights = { [40] = true }; SousouPathCharDB.trainedAt = nil
local q = OFA.Data.quests[7]
SousouPathCharDB.route = { v = 2, sig = Rt.Signature(), level = 12, toLevel = 13, hours = 1, added = {}, known = {}, steps = {
  { 'train', nil, 40, 56.0, 52.0, 12, 1, 30, nil, 'Trainer Bob' },
  { 'vendor', nil, 40, 56.2, 52.2, 12, 1, 60, nil, 'Merchant Ann' },
  { 'pickup', 7, q.P.z, q.P.x, q.P.y, 12, 2, 100 },
} }
Rt.building = nil; Rt.rebuiltAt = nil; OFA.Guide.snap = nil
OFA.Recompute()
assert(OFA.plan.steps[1].kind == 'train', 'next step: the class trainer')
local t = OFA.UI.VisibleText():gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', '')
assert(t:find('Train your new spells') and t:find('Trainer Bob') and t:find('Merchant Ann'), 'box: service stops: ' .. t)
-- a profession trainer does not count
IsTradeskillTrainer = function() return true end
FIRE('TRAINER_SHOW'); OFA.Recompute()
assert(OFA.plan.steps[1].kind == 'train' and SousouPathCharDB.trainedAt == nil, 'profession trainer: still to do')
IsTradeskillTrainer = function() return false end
FIRE('TRAINER_SHOW'); OFA.Recompute()
assert(OFA.plan.steps[1].kind == 'vendor' and SousouPathCharDB.trainedAt == 12, 'trained: next the merchant')
FIRE('MERCHANT_SHOW'); OFA.Recompute()
assert(OFA.plan.steps[1].kind == 'pickup', 'merchant done: next the quest')
IsTradeskillTrainer = nil
SousouPathCharDB.flights = nil; SousouPathCharDB.route = nil; SousouPathCharDB.trainedAt = nil
STATE.mapID = 1429; STATE.x = 0.48; STATE.y = 0.42
""")

run("markers over the step NPC and mobs; arrow: in the area means search here", """
local OFA = SousouPath
STATE.level = 3; STATE.mapID = 1429; STATE.x = 0.48; STATE.y = 0.42
STATE.completed = {[783] = true}; STATE.log = {}; STATE.objectives = {}
SousouPathCharDB.route = nil; OFA.Route.building = nil
local cvars = { nameplateShowFriendlyNPCs = '0' }
local oldGetCVar, oldUnitName = GetCVar, UnitName
GetCVar = function(k) return cvars[k] end
SetCVar = function(k, v) cvars[k] = v end
local units = {}
local plates = {}
UnitName = function(u) return units[u] or (u == 'player' and 'Me') or nil end
UnitCanAttack = function(_, u) return u == 'nameplate2' end
C_NamePlate = {
  GetNamePlateForUnit = function(u) plates[u] = plates[u] or CreateFrame('Frame'); plates[u].namePlateUnitToken = u; return plates[u] end,
  GetNamePlates = function() local o = {} for _, p in pairs(plates) do o[#o + 1] = p end return o end,
}
OFA.Recompute(); OFA.Route.Finish(); OFA.Recompute(); OFA.Guide.snap = nil; SousouPath.UI.Refresh()
local st = OFA.Guide.Shown()
assert(st, 'a stop shown')
local it = st.items[1]
local q = OFA.Data.quests[it.q]
local who = (it.kind == 'pickup' and q.s and q.s.n) or (q.f and q.f.n)
local p = it.kind == 'pickup' and q.P or q.F
-- standing next to the NPC of the step
STATE.mapID = OFA.Zones[p.z].ui; STATE.x = p.x / 100; STATE.y = p.y / 100
OFA.Marks.Update()
assert(cvars.nameplateShowFriendlyNPCs == '1', 'near the NPC of the step: friendly NPC nameplates on')
units.nameplate1 = who
FIRE('NAME_PLATE_UNIT_ADDED', 'nameplate1')
assert(plates.nameplate1.sousouMark and plates.nameplate1.sousouMark:IsShown(), 'star over the NPC of the step: ' .. tostring(who))
units.nameplate3 = 'Somebody Else'
FIRE('NAME_PLATE_UNIT_ADDED', 'nameplate3')
assert(not plates.nameplate3.sousouMark, 'no mark over other NPCs')
-- walking away: the user's setting comes back
STATE.mapID = 1429; STATE.x = 0.10; STATE.y = 0.10
OFA.Marks.Update()
assert(cvars.nameplateShowFriendlyNPCs == '0', 'away from the NPC: friendly nameplates as they were')
-- the switch in the options turns them off (and back on)
SousouPath.Window.Toggle('options'); if not SousouPathWindow.shown then SousouPath.Window.Toggle('options') end
SousouPath.Window.Refresh()
local sw
for _, fr in ipairs(frames) do if fr.label and fr.label.text == 'Markers on NPCs and mobs' then sw = fr end end
assert(sw, 'markers switch in the options')
-- off
SlashCmdList.SOUSOUPATH('marks off')
FIRE('NAME_PLATE_UNIT_ADDED', 'nameplate1')
assert(not plates.nameplate1.sousouMark:IsShown(), 'marks off: no star')
SlashCmdList.SOUSOUPATH('marks on')
-- arrow: an area of spots; anywhere within 60 yd of a spot = search here (not "go to the next spot")
local A = OFA.Arrow
SousouPathDB.arrow = true
A.SetGoal({ z = 12, x = 40, y = 40, text = 'Kill', spots = { {40, 40}, {44, 40}, {48, 40} } })
STATE.mapID = 1429; STATE.x = 0.455; STATE.y = 0.40           -- between two spots, far from the first one
A.Tick()
local txt = {}
for _, fr in ipairs(frames) do if type(fr.text) == 'string' then txt[#txt + 1] = fr.text end end
assert(table.concat(txt, ' '):find('Search here'), 'inside the area: search here')
STATE.x = 0.70; STATE.y = 0.70
A.Tick()
A.SetGoal(nil)
UnitName = oldUnitName; UnitCanAttack = nil; C_NamePlate = nil; GetCVar = oldGetCVar; SetCVar = nil
STATE.mapID = 1429; STATE.x = 0.48; STATE.y = 0.42
""")

run("1.0.7: zones of the old hand-written path reset once per character", """
local OFA = SousouPath
STATE.level = 13
SousouPathCharDB.paths107 = nil
SousouPathCharDB.zones = { [40] = true, [44] = true }          -- old path: Westfall, Redridge
SousouPathCharDB.route = { steps = {} }
SousouPathCharDB.wizardDone = true
OFA.ApplyDefaults()
local z = SousouPathCharDB.zones
assert(not (z[40] and not z[148]) and z[148], 'zones reset to the computed path (Darkshore in)')
assert(SousouPathCharDB.route == nil and not SousouPathCharDB.wizardDone, 'route cleared, wizard shown again')
-- only once: a later change of zones stays
SousouPathCharDB.zones = { [40] = true }
SousouPathCharDB.wizardDone = true
OFA.ApplyDefaults()
assert(SousouPathCharDB.zones[40] and SousouPathCharDB.wizardDone, 'the reset happens only once')
-- a new character (no zones yet): nothing to reset, just the recommended path
SousouPathCharDB = {}
OFA.ApplyDefaults()
assert(SousouPathCharDB.paths107 and next(SousouPathCharDB.zones), 'new character: recommended path')
SousouPathCharDB.wizardDone = true
STATE.level = 3
""")

run("arrow toward another zone: to the skycutter dock first", """
local OFA, A = SousouPath, SousouPath.Arrow
SousouPathDB.arrow = true; SousouPathDB.shown = true
STATE.race = 95; STATE.raceToken = 'Skyborne'
STATE.mapID = 2521; STATE.x = 0.6225; STATE.y = 0.7475            -- Valanaar
local dep, words = A.Leg(16593, 148)
assert(dep and dep.place == 'High Order dock' and dep.to == 'Stormwind City', 'Zephras -> Darkshore: High Order dock first')
assert(words:find('skycutter to Stormwind City') and words:find('boat to Darkshore'), 'trip in words: ' .. tostring(words))
A.SetGoal({ z = 148, x = 36, y = 45, text = 'Pick up Bashal Aran' })
A.Tick()
local txt = {}
for _, fr in ipairs(frames) do if type(fr.text) == 'string' then txt[#txt + 1] = fr.text end end
local all = table.concat(txt, ' | ')
assert(all:find('Skycutter to Stormwind City %(High Order dock%)'), 'arrow: to the dock: ' .. all)
-- at the dock
STATE.x = 0.6571; STATE.y = 0.8326
A.Tick()
txt = {}
for _, fr in ipairs(frames) do if type(fr.text) == 'string' then txt[#txt + 1] = fr.text end end
assert(table.concat(txt, ' | '):find('Take the skycutter'), 'at the dock: take the skycutter')
-- then in Stormwind: to the harbor for the boat to Darkshore
STATE.mapID = 1453; STATE.x = 0.5124; STATE.y = 0.8573
A.Tick()
txt = {}
for _, fr in ipairs(frames) do if type(fr.text) == 'string' then txt[#txt + 1] = fr.text end end
assert(table.concat(txt, ' | '):find('Boat to Darkshore %(Stormwind Harbor%)'), 'Stormwind: to the harbor: ' .. table.concat(txt, ' | '))
A.SetGoal(nil)
STATE.race = 1; STATE.raceToken = nil; STATE.mapID = 1429; STATE.x = 0.48; STATE.y = 0.42
""")

run("arrow never disappears: every place you can be, every kind of goal", """
local OFA, A = SousouPath, SousouPath.Arrow
SousouPathDB.arrow = true; SousouPathDB.shown = true
STATE.facing = 0
-- continents like the game: Eastern Kingdoms, Kalimdor, Zephras Isle on its own map
local CONT = { E = 1, K = 2 }
local oldW, oldInfo = C_Map.GetWorldPosFromMapPos, C_Map.GetMapInfo
local function zoneOfUi(ui) for z, Z in pairs(OFA.Zones) do if Z.ui == ui then return z, Z end end end
C_Map.GetWorldPosFromMapPos = function(ui, v)
  local z, Z = zoneOfUi(ui)
  local c = Z and (Z.race and 3 or CONT[Z.cont]) or 9
  return c, CreateVector2D(-v.y * 3000 + ui, -v.x * 3000)
end
-- a cave with its own map (Fargodeep Mine) inside Elwynn
C_Map.GetMapInfo = function(ui) if ui == 99001 then return { mapID = 99001, parentMapID = 1429 } end return { mapID = ui, parentMapID = 0 } end
local places = {
  { 'Elwynn', 1429, 0.48, 0.42 }, { 'Fargodeep Mine (cave map)', 99001, 0.40, 0.80 }, { 'Stormwind', 1453, 0.51, 0.85 },
  { 'Darkshore', 1439, 0.36, 0.45 }, { 'Zephras Isle', 2521, 0.62, 0.74 }, { 'Durotar', 1411, 0.50, 0.40 },
  { 'unknown map (instance)', 88888, 0.5, 0.5 },
}
local goals = {
  { z = 12, x = 40, y = 60, text = 'Turn in X' },
  { z = 40, x = 56, y = 52, text = 'Talk to Thor' },
  { z = 148, x = 36, y = 45, text = 'Pick up Bashal Aran' },
  { z = 33, x = 30, y = 30, text = 'Kill raptors', spots = { {30, 30}, {32, 31} } },
  { z = 16593, x = 62, y = 72, text = 'Back to Zephras' },
  { z = 440, x = 50, y = 28, text = 'Tanaris step' },
  { text = 'Use your Hearthstone', sub = 'back to Innkeeper Farley' },
}
local bad = {}
for _, pl in ipairs(places) do
  STATE.mapID, STATE.x, STATE.y = pl[2], pl[3], pl[4]
  for _, g0 in ipairs(goals) do
    local g = {}
    for k, v in pairs(g0) do g[k] = v end
    A.SetGoal(g); A.Tick()
    local s = A.Shown()
    local useful = s.frame and s.label ~= '' and (s.arrow or s.ring or s.sub ~= '' or s.dist ~= '')
    if not useful then bad[#bad + 1] = pl[1] .. ' -> ' .. g0.text .. ' [' .. s.label .. '|' .. s.sub .. '|' .. s.dist .. ']' end
  end
end
assert(#bad == 0, 'the arrow shows nothing useful: ' .. table.concat(bad, '; '))
-- the cave counts as Elwynn: a direction, not just text
STATE.mapID, STATE.x, STATE.y = 99001, 0.40, 0.80
A.SetGoal({ z = 12, x = 40, y = 60, text = 'Turn in X' }); A.Tick()
assert(A.Shown().arrow or A.Shown().ring, 'inside a cave map: the arrow still points')
C_Map.GetWorldPosFromMapPos, C_Map.GetMapInfo = oldW, oldInfo
-- box collapsed: the arrow still follows the step
SousouPathCharDB.route = nil; OFA.Route.building = nil
STATE.mapID, STATE.x, STATE.y = 1429, 0.48, 0.42
OFA.Recompute(); OFA.Route.Finish(); OFA.Recompute(); OFA.Guide.snap = nil
SousouPathFrame.collapsed = true
A.SetGoal(nil)
OFA.UI.Refresh()
assert(A.Shown().frame and A.Shown().label ~= '', 'box collapsed: the arrow still shows the step')
SousouPathFrame.collapsed = false; OFA.UI.Refresh()
A.SetGoal(nil)
STATE.mapID, STATE.x, STATE.y = 1429, 0.48, 0.42
""")

run("route build in time slices: same route, no freeze, safe with other plans in between", """
local OFA = SousouPath
STATE.level = 3; STATE.mapID = 1429; STATE.x = 0.48; STATE.y = 0.42; STATE.completed = {[783] = true}; STATE.log = {}
local ctx = OFA.BuildContext(); ctx.zones = { [12] = true, [40] = true, [44] = true }; ctx.stopLevel = 20
local a = OFA.Sim.New(ctx)
while not OFA.Sim.Advance(a) do end                       -- outside the game: no slices
local clock = 0
debugprofilestop = function() clock = clock + 0.5; return clock end   -- every check costs 0.5 ms
local b = OFA.Sim.New(ctx)
local frames = 0
while not OFA.Sim.Advance(b) do
  frames = frames + 1
  OFA.Recompute()                                         -- the box and a live plan run between two slices
  OFA.Router.TeleportFor({ classBit = 2 ^ 7, faction = 'A', level = 40 }, 33, 1519)
end
debugprofilestop = nil
assert(frames > 5, 'the build must be cut in slices: ' .. frames)
assert(#a.steps == #b.steps and math.abs(a.seconds - b.seconds) < 1, string.format('same route with slices: %d/%d steps, %.0f/%.0f s', #a.steps, #b.steps, a.seconds, b.seconds))
""")

run("quest started by an item: kill the creature, loot the item, use it", """
local OFA, Rt, UB = SousouPath, SousouPath.Route, SousouPath.UseItem
local q = OFA.Data.quests[91740]
assert(q and q.P and q.s.drop == "Croaky's Head" and q.s.n == 'Croaky', [[Croaky's Head starts at Croaky]])
STATE.level = 11; STATE.mapID = 1429; STATE.x = q.P.x / 100; STATE.y = q.P.y / 100
STATE.completed = {[783] = true}; STATE.log = {}; STATE.objectives = {}
SousouPathDB.wizardDone = true
SousouPathCharDB.route = { v = 2, sig = Rt.Signature(), level = 11, toLevel = 12, hours = 1, added = {}, known = {}, steps = {
  { 'pickup', 91740, q.P.z, q.P.x, q.P.y, 11, 1, 30 },
  { 'turnin', 91740, q.F.z, q.F.x, q.F.y, 11, 2, 300, 880 },
} }
Rt.building = nil; Rt.rebuiltAt = nil; OFA.Guide.snap = nil
OFA.Recompute()
local t = OFA.UI.VisibleText():gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', '')
assert(t:find('Kill Croaky') and t:find([[Loot "Croaky's Head" and use it]], 1, true), 'box: kill, loot, use: ' .. t)
-- looted: the button uses the item
STATE.items = { [q.s.item] = 1 }; STATE.useSpell = { [q.s.item] = 'Begin quest' }
OFA.Recompute()
assert(UB.frame:IsShown() and UB.frame:GetAttribute('item') == 'item:' .. q.s.item, 'button: the item that starts the quest')
STATE.items = {}; STATE.useSpell = {}
SousouPathCharDB.route = nil; STATE.level = 3; STATE.mapID = 1429; STATE.x = 0.48; STATE.y = 0.42
STATE.completed = {[783] = true, [7] = true}
FIRE('QUEST_LOG_UPDATE')
""")

run("the box, the window and the wizard give the same time to the next level", """
local OFA, Rt = SousouPath, SousouPath.Route
STATE.level = 59; STATE.xp = 2000; STATE.xpMax = 209800
STATE.mapID = 1423; STATE.x = 0.75; STATE.y = 0.53
STATE.completed = {[783] = true}; STATE.log = {}; STATE.objectives = {}
SousouPathDB.wizardDone = true
OFA.Guide.xpSamples, OFA.Guide.xpGained = {}, 0            -- no pace measured yet (just out of the wizard)
-- a route of 6 hours: many quick turn-ins first (rich steps), the level-up at the very end
local steps = {}
local qs = {}
for id, q in pairs(OFA.Data.quests) do if q.P and q.F and q.lvl and q.lvl >= 55 and #qs < 90 then qs[#qs + 1] = q end end
for i, q in ipairs(qs) do
  steps[#steps + 1] = { 'flight', nil, q.P.z, q.P.x, q.P.y, 59, i, i * 200, nil, 'FM ' .. i }
end
-- like the route builder: a record carries the level at its start; the turn-in that levels up, then level 60
steps[#steps + 1] = { 'turnin', qs[1].id, qs[1].F.z, qs[1].F.x, qs[1].F.y, 59, 99, 21600, 5000 }
steps[#steps + 1] = { 'flight', nil, qs[1].F.z, qs[1].F.x, qs[1].F.y, 60, 100, 21700, nil, 'FM end' }
SousouPathCharDB.route = { v = 2, sig = Rt.Signature(), level = 59, toLevel = 60, hours = 6, added = {}, known = {}, steps = steps }
Rt.building = nil; Rt.rebuiltAt = nil; OFA.Guide.snap = nil
OFA.Recompute()
local t = SousouPathFrame.info.text or ''
assert(t:find('6h 00m to lvl 60') or t:find('5h 5') , 'box: the route time to 60 (6 h), not a guess from the first steps: ' .. t)
assert(math.abs((OFA.plan.routeLeft or 0) - 21700) <= 400, 'window: the same 6 h to the end of the route')
-- your pace on the route is measured (20 minutes for 10 minutes of route: twice as slow): box and window give
-- the same time, twice the route's
local now = GetTime()
OFA.Guide.routeRef = OFA.plan.routeRef
OFA.Guide.routeSamples = { { now - 1200, OFA.plan.routeClock - 600 }, { now, OFA.plan.routeClock } }
local secs, rate, est = OFA.Guide.TimeToLevel(OFA.plan, OFA.ctx, 60, now)
assert(not est and math.abs(secs - 2 * OFA.plan.levelAt[60]) < 2, 'route time x your pace: ' .. tostring(secs))
-- XP in bursts does not change it: only the route's progress
OFA.Guide.xpSamples, OFA.Guide.xpGained = { { now - 600, 0 } }, 0
OFA.Guide.AddXP(now, 50000)
assert(math.abs(OFA.Guide.TimeToLevel(OFA.plan, OFA.ctx, 60, now) - secs) < 2, 'an XP burst does not swing the time')
OFA.Recompute()
t = SousouPathFrame.info.text or ''
local hm = string.format('%dh %02dm', math.floor(secs / 3600), math.floor(secs / 60) % 60)
assert(t:find(hm, 1, true), 'box: ' .. hm .. ': ' .. t)
OFA.Window.Toggle('route')
local w = OFA.Window.SumText and OFA.Window.SumText() or ''
OFA.Window.Toggle()
assert(w:find(hm, 1, true), 'window: the same time as the box: ' .. w .. ' / ' .. hm)
-- 20 minutes on one long step that the route gives 25 minutes: no step done, but no slowdown either
OFA.Guide.routeSamples = { { now - 1200, OFA.plan.routeClock } }
OFA.Guide.curStep = 1500
local s2 = OFA.Guide.TimeToLevel(OFA.plan, OFA.ctx, 60, now)
assert(math.abs(s2 - OFA.plan.levelAt[60]) < 2, 'a long step within its time: the route time as is: ' .. tostring(s2))
-- ... the same step after 30 minutes when the route gives it 15: slower (x2), not stuck at the maximum
OFA.Guide.routeSamples = { { now - 1800, OFA.plan.routeClock } }
OFA.Guide.curStep = 900
local s3 = OFA.Guide.TimeToLevel(OFA.plan, OFA.ctx, 60, now)
assert(math.abs(s3 - 2 * OFA.plan.levelAt[60]) < 2, 'a step taking twice its time: x2: ' .. tostring(s3))
OFA.Guide.xpSamples, OFA.Guide.xpGained, OFA.Guide.routeSamples = {}, 0, {}
SousouPathCharDB.route = nil; STATE.level = 3; STATE.xp = 100; STATE.xpMax = 2800; STATE.mapID = 1429; STATE.x = 0.48; STATE.y = 0.42
STATE.completed = {[783] = true, [7] = true}
FIRE('QUEST_LOG_UPDATE')
""")

run("time to level from the XP you really need, not the level the route expected", """
local OFA, Rt = SousouPath, SousouPath.Route
STATE.level = 59; STATE.xp = 174000; STATE.xpMax = 209800; STATE.mapID = 1423; STATE.x = 0.5; STATE.y = 0.5
STATE.completed = {[783] = true}; STATE.log = {}; STATE.objectives = {}
SousouPathDB.wizardDone = true
OFA.Guide.xpSamples, OFA.Guide.xpGained, OFA.Guide.routeSamples = {}, 0, {}
local qs = {}
for id, q in pairs(OFA.Data.quests) do if q.F and q.lvl and q.lvl >= 55 and #qs < 8 then qs[#qs + 1] = q end end
-- the route thought you would be 60 after the first turn-in; you still need 35.8k XP: 10k per turn-in (18k with mobs)
local steps = {}
for i, q in ipairs(qs) do steps[#steps + 1] = { 'turnin', q.id, q.F.z, q.F.x, q.F.y, i == 1 and 59 or 60, i, i * 600, 10000 } end
SousouPathCharDB.route = { v = 2, sig = Rt.Signature(), level = 59, toLevel = 60, hours = 1, added = {}, known = {}, steps = steps }
for _, q in ipairs(qs) do STATE.log[#STATE.log + 1] = { id = q.id, complete = true } end
Rt.building = nil; OFA.Guide.snap = nil
OFA.Recompute()
local secs = OFA.Guide.TimeToLevel(OFA.plan, OFA.ctx, 60, GetTime())
assert(secs and math.abs(secs - 1200) < 2, 'two turn-ins needed, not one: ' .. tostring(secs))
SousouPathCharDB.route = nil; STATE.log = {}; STATE.level = 3; STATE.xp = 100; STATE.xpMax = 2800; STATE.mapID = 1429; STATE.x = 0.48; STATE.y = 0.42
FIRE('QUEST_LOG_UPDATE')
""")

run("is the quest really offered: giver not there, giver without the quest, quests unlocked: popups", """
local OFA, Rt, A = SousouPath, SousouPath.Route, SousouPath.Availability
local shown = {}
StaticPopupDialogs = {}
StaticPopup_Show = function(k) shown[#shown + 1] = k; local d = StaticPopupDialogs[k]; if d and d.OnAccept then d.OnAccept() end end
STATE.level = 56; STATE.completed = {[783] = true}; STATE.log = {}; STATE.objectives = {}
SousouPathDB.wizardDone = true; SousouPathDB.ignored = {}
local q = OFA.Data.quests[84318]
STATE.mapID = 1423; STATE.x = q.P.x / 100; STATE.y = q.P.y / 100
SousouPathCharDB.route = { v = 2, sig = Rt.Signature(), level = 56, toLevel = 57, hours = 1, added = {}, known = {}, steps = {
  { 'pickup', 84318, q.P.z, q.P.x, q.P.y, 56, 1, 30 },
  { 'turnin', 84318, q.F.z, q.F.x, q.F.y, 56, 2, 600, 5000 },
} }
Rt.building = nil; OFA.Guide.snap = nil
OFA.Recompute()
assert(OFA.plan.steps[1].kind == 'pickup' and OFA.plan.steps[1].q == 84318, 'the step: pick up Oi!')
assert(OFA.NpcIds and OFA.NpcIds['Orthas'], 'Orthas is a known NPC')
-- at the spot, nobody called Orthas around: after a few seconds, the popup; Skip leaves the quest out
A.Tick(1000); A.Tick(1005)
assert(#shown == 0, 'not before the wait')
A.Tick(1013)
assert(#shown == 1 and SousouPathDB.ignored[84318], 'giver not there: popup, skipped')
-- asked once per quest
A.Tick(1030); assert(#shown == 1, 'one popup per quest')
-- a giver who is there but does not offer the quest
SousouPathDB.ignored = {}; OFA.Recompute()
local q2 = OFA.Data.quests[7]
SousouPathCharDB.route.steps = { { 'pickup', 7, q2.P.z, q2.P.x, q2.P.y, 56, 1, 30 } }
STATE.mapID = 1429
OFA.Recompute()
local oldName = UnitName
UnitName = function(u) if u == 'npc' then return q2.s.n end return oldName(u) end
C_GossipInfo = { GetAvailableQuests = function() return { { questID = 12345, title = 'Something else' } } end }
A.OnTalk('GOSSIP_SHOW')
assert(#shown == 2 and SousouPathDB.ignored[7], 'giver without the quest: popup, skipped')
C_GossipInfo = { GetAvailableQuests = function() return { { questID = 7, title = q2.name } } end }
SousouPathDB.ignored = {}; OFA.Recompute()
A.OnTalk('GOSSIP_SHOW')
assert(#shown == 2, 'quest offered: no popup')
UnitName = oldName; C_GossipInfo = nil
-- a quest turned in outside the route that unlocks quests in your zones: recalculate?
local nUnlock = A.Unlocked(function(x) return x.pre ~= nil end)
assert(type(nUnlock) == 'number', 'unlocked count')
StaticPopupDialogs = nil; StaticPopup_Show = nil
SousouPathDB.ignored = {}; SousouPathCharDB.route = nil; STATE.level = 3; STATE.mapID = 1429; STATE.x = 0.48; STATE.y = 0.42
FIRE('QUEST_LOG_UPDATE')
""")

run("learning from how you play: XP from mobs, pace on the route", """
local OFA, L = SousouPath, SousouPath.Learn
SousouPathCharDB.learn = nil
assert(L.MobFactor() == nil, 'nothing learned yet')
L.Apply(); assert(OFA.Router.MOB_XP_FACTOR == 0.8, 'default mob share')
-- quest turn-ins (event before or after the XP) and kills: 40k quest XP, 20k from kills, 10k rested kills left out
local t = 100
for i = 1, 4 do
  L.OnTurnIn(5000, t); L.OnXP(5000, t, false)          -- turn-in first
  t = t + 60
  L.OnXP(5000, t, false); L.OnTurnIn(5000, t)          -- XP first
  t = t + 60
  L.OnXP(5000, t, false)                               -- a few kills
  t = t + 60
end
L.OnXP(10000, t, true)                                 -- rested: not counted
local d = SousouPathCharDB.learn
assert(math.abs(d.q - 40000) < 1 and math.abs(d.o - 20000) < 1, 'quest ' .. d.q .. ' / kills ' .. d.o)
assert(math.abs(L.MobFactor() - 0.5) < 0.01, 'mob share 0.5: ' .. tostring(L.MobFactor()))
L.Apply(); assert(math.abs(OFA.Router.MOB_XP_FACTOR - 0.5) < 0.01, 'the route builder uses it')
-- pace: noted in a session, counted at the next login; used after two sessions
local oldRF = OFA.Guide.RouteFactor
OFA.Guide.RouteFactor = function() return 1.5 end
L.NotePace(0); L.FoldPace(); assert(L.Pace() == nil, 'one session is not enough')
L.NotePace(0); L.FoldPace(); assert(math.abs(L.Pace() - 1.5) < 0.01, 'pace learned: ' .. tostring(L.Pace()))
OFA.Guide.RouteFactor = oldRF
SousouPathCharDB.learn = nil; L.Apply()
""")

run("grind step and death skip line in the box", """
local OFA, Rt = SousouPath, SousouPath.Route
STATE.level = 5; STATE.mapID = 1429; STATE.x = 0.30; STATE.y = 0.85
STATE.completed = {[783] = true}; STATE.log = {}; STATE.objectives = {}
SousouPathDB.wizardDone = true
local q = OFA.Data.quests[7]
SousouPathCharDB.route = { v = 2, sig = Rt.Signature(), level = 5, toLevel = 6, hours = 1, added = {}, known = {}, steps = {
  { 'grind', nil, 12, 40.0, 62.0, 5, 1, 300, 900, 'Kobold Vermin', 6 },
  { 'pickup', 7, q.P.z, q.P.x, q.P.y, 6, 2, 600 },
} }
Rt.building = nil; OFA.Guide.snap = nil
OFA.Recompute()
assert(OFA.plan.steps[1].kind == 'grind', 'the step: grind')
local t = OFA.UI.VisibleText():gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', '')
assert(t:find('Kill Kobold Vermin') and t:find('Grind to level 6'), 'box: grind: ' .. t)
assert(t:find('die and release'), 'box: death skip from the far south of Elwynn at level 5: ' .. t)
STATE.level = 6; OFA.Recompute()
assert(OFA.plan.steps[1].kind == 'pickup', 'level reached: grind done')
SousouPathCharDB.route = nil; STATE.level = 3; STATE.x = 0.48; STATE.y = 0.42
FIRE('QUEST_LOG_UPDATE')
""")

run("sharing with the other players: records, reports, corrections, messages", """
local OFA, C, S, Rec = SousouPath, SousouPath.Community, SousouPath.Sync, SousouPath.Recorder
SousouPathDB.contrib = nil; SousouPathDB.sync = nil; SousouPathDB.share = nil
-- a report and back; bad ones refused
local q = { [7] = { a = { 12, 48.2, 41.9 }, f = { 12, 48.9, 41.6 }, o = { { 12, 52.1, 40.0 }, { 12, 55, 38 } }, l = 5 }, [33] = { m = 'A', l = 7 } }
local txt = C.Encode(q)
local back = C.Decode(txt)
assert(back and back[7].a[2] == 48.2 and #back[7].o == 2 and back[33].m == 'A', 'report round trip: ' .. txt)
assert(C.Decode('7:a12,48.2,41.9;x1') == nil and C.Decode('7:a12,148,41') == nil and C.Decode('os.exit()') == nil, 'bad reports refused')
-- corrections: one other player alone changes nothing, two who agree do; yours wins
local Q = OFA.Data.quests[7]
local sx, sy = Q.s.x, Q.s.y
C.Apply(nil, { { [7] = { a = { Q.s.z, sx + 10, sy } } } })
assert(Q.s.x == sx, 'one player: no correction')
C.Apply(nil, { { [7] = { a = { Q.s.z, sx + 10, sy } } }, { [7] = { a = { Q.s.z, sx + 10.6, sy + 0.4 } } } })
assert(math.abs(Q.s.x - (sx + 10.3)) < 0.01, 'two players agree: giver moved')
C.Apply({ [7] = { a = { Q.s.z, sx - 5, sy } } }, { { [7] = { a = { Q.s.z, sx + 10, sy } } }, { [7] = { a = { Q.s.z, sx + 10, sy } } } })
assert(Q.s.x == sx - 5, 'your own record wins')
C.Apply(nil, {})
assert(Q.s.x == sx and Q.s.y == sy, 'corrections undone when worked out again')
-- a quest not offered: two players, none got it
C.Apply(nil, { { [33] = { m = 'A' } }, { [33] = { m = 'N' } } })
assert(OFA.Data.quests[33].communityMissing, 'two players: not offered')
C.Apply(nil, { { [33] = { m = 'A' } }, { [33] = { m = 'N' } }, { [33] = { a = { 12, 1, 1 } } } })
assert(not OFA.Data.quests[33].communityMissing, 'someone got it: kept')
C.Apply(nil, {})
-- the recorder: accepting a quest keeps where you are
STATE.mapID = 1429; STATE.x = 0.482; STATE.y = 0.419
FIRE('QUEST_ACCEPTED', 1, 7)
local c = SousouPathDB.contrib
assert(c and c.id and #c.id == 8 and c.q[7] and c.q[7].a[2] == 48.2, 'accepted: where you are')
assert(c.v >= 1, 'version moves on')
SousouPathDB.share = false; FIRE('QUEST_ACCEPTED', 1, 33); assert(not c.q[33], 'sharing off: nothing recorded'); SousouPathDB.share = nil
-- messages
local sent = {}
C_ChatInfo = { SendAddonMessage = function(p, m, ch, to) sent[#sent + 1] = { m, ch, to } end, RegisterAddonMessagePrefix = function() end }
local function pump(n) for i = 1, n or 50 do S.Pump() end end
-- a report arriving in parts, out of order
S.Status()
local rep = C.Encode({ [7] = { a = { 12, 60, 60 } }, [10] = { f = { 12, 30, 30 } } })
local p1, p2 = rep:sub(1, 10), rep:sub(11)
S.OnMessage('SousouPath', 'R:abc123:3:2:2:' .. p2, 'WHISPER', 'Bob')
assert(not SousouPathDB.sync.reports.abc123, 'half a report: not yet')
S.OnMessage('SousouPath', 'R:abc123:3:1:2:' .. p1, 'WHISPER', 'Bob')
assert(SousouPathDB.sync.reports.abc123 and SousouPathDB.sync.reports.abc123.v == 3, 'whole report kept')
S.OnMessage('SousouPath', 'R:bad999:1:1:1:7:zz;;', 'WHISPER', 'Bob')
assert(not SousouPathDB.sync.reports.bad999, 'invalid report dropped')
-- index: asks for the reports it lacks or holds older
sent = {}
S.OnMessage('SousouPath', 'I:abc123.3,new777.2,abc124.1', 'WHISPER', 'Bob')
pump()
local asked = {}
for _, m in ipairs(sent) do if m[1]:sub(1, 2) == 'G:' then asked[m[1]:sub(3)] = true end end
assert(asked.new777 and asked.abc124 and not asked.abc123, 'asks only for what it lacks')
-- a request: the report goes back in parts
sent = {}
S.OnMessage('SousouPath', 'G:abc123', 'WHISPER', 'Bob')
pump()
assert(#sent >= 1 and sent[1][1]:find('^R:abc123:3:1:') and sent[1][3] == 'Bob', 'report sent back')
-- hello: answered, contact kept, summary sent
sent = {}
S.OnMessage('SousouPath', 'H:1.0.12', 'WHISPER', 'Carol')
pump()
assert(SousouPathDB.sync.contacts.Carol, 'contact kept')
local kinds = {}
for _, m in ipairs(sent) do kinds[m[1]:sub(1, 1)] = true end
assert(kinds.W and kinds.S, 'welcome and summary sent')
-- names from contacts: one hello every 20 seconds, never twice
sent = {}
S.OnMessage('SousouPath', 'A:Dave,Erin', 'WHISPER', 'Carol')
S.Tick(10000); S.Tick(10001); S.Tick(10005)
local hellos = 0
for _, m in ipairs(sent) do if m[1]:sub(1, 2) == 'H:' and m[2] == 'WHISPER' then hellos = hellos + 1 end end
assert(hellos == 1, 'one hello at a time: ' .. hellos)
-- nothing goes out in combat
sent = {}
S.Send('S:1:1', 'WHISPER', 'Zed')
local oldC = UnitAffectingCombat
UnitAffectingCombat = function() return true end
pump(); assert(#sent == 0, 'nothing in combat')
UnitAffectingCombat = oldC
pump(); assert(#sent == 1, 'sent after combat')
C_ChatInfo = nil
SousouPathDB.contrib = nil; SousouPathDB.sync = nil
""")

run("share data: export, import, community count, reminder with a link", """
local OFA, SH = SousouPath, SousouPath.Share
SousouPathDB.contrib = nil; SousouPathDB.sync = nil; SousouPathDB.share = nil; SousouPathDB.shareRemind = nil
STATE.mapID = 1429; STATE.x = 0.482; STATE.y = 0.419
for i, id in ipairs({ 7, 33, 15, 18, 21, 46, 47, 52, 54, 60, 61, 62, 83, 85, 86, 87 }) do
  if OFA.Data.quests[id] then FIRE('QUEST_ACCEPTED', 1, id) end
end
local c = SousouPathDB.contrib
local txt = SH.Export()
assert(txt:find('^SP1:' .. c.id .. ':%d+:'), 'export: ' .. txt:sub(1, 40))
-- what the text holds, the community count
local st = SH.Stats()
assert(st.quests >= 15 and st.givers == st.quests, 'stats: ' .. st.quests .. ' / ' .. st.givers)
SousouPathDB.sync = { reports = { zzzz9999 = { v = 1, d = '7:a12,1,1', at = 1 } } }
assert(SH.Players() == 2, 'community: you and one more: ' .. SH.Players())
-- the reminder: once, with the link; not again the same day; the link opens the window
PRINTED()
assert(SH.NewFacts() >= 15, 'new facts: ' .. SH.NewFacts())
assert(SH.Remind(), 'reminder shown')
local p = table.concat(PRINTED(), ' ')
assert(p:find('Haddon:sousoupath:share', 1, true), 'link in the chat: ' .. p)
assert(not SH.Remind(), 'not twice')
assert(SH.OnLink('addon:sousoupath:share'), 'our link')
assert(not SH.OnLink('item:1234'), 'other links: the game')
assert(SousouPathShare and SousouPathShare:IsShown(), 'link opens the window')
assert(SH.NewFacts() > 0, 'opening the window is not sharing')
SH.Shared()
assert(SH.NewFacts() == 0, 'I shared this: nothing new')
SousouPathShare:Hide()
SousouPathDB.contrib = nil; SousouPathDB.sync = nil
""")

run("quest notes: written, cleaned, shared, shown", """
local OFA, C, Rec, N = SousouPath, SousouPath.Community, SousouPath.Recorder, SousouPath.Notes
SousouPathDB.contrib = nil; SousouPathDB.sync = nil
local Q = OFA.Data.quests[7]
assert(Rec.SetNote(7, '  the giver |cffff0000walks|r around\\n the camp  '), 'note saved')
local mine = C.Notes(7)
assert(mine == 'the giver walks around the camp', 'cleaned: [' .. tostring(mine) .. ']')
local v = SousouPathDB.contrib.v
Rec.SetNote(7, 'the giver walks around the camp'); assert(SousouPathDB.contrib.v == v, 'same note: nothing new')
assert(#C.CleanNote(string.rep('x', 300)) == C.MAX_NOTE, 'note cut')
-- in the report and back, with letters outside ASCII
Rec.SetNote(33, 'dietro la tenda, è facile; ok/no~')
local back = C.Decode(C.Encode(SousouPathDB.contrib.q))
assert(back[7].n == 'the giver walks around the camp' and back[33].n == 'dietro la tenda, è facile; ok/no~', 'notes round trip')
assert(C.Decode('7:nab-zz') == nil and C.Decode('7:n-4') == nil, 'bad notes refused')
-- the other players' notes: kept once each, shown in the tooltip
C.Apply(nil, { { [7] = { n = 'Kill the boars first' } }, { [7] = { n = 'kill the boars FIRST' } }, { [7] = { n = 'Loot the crate' } } })
local _, others = C.Notes(7)
assert(#others == 2, 'others: ' .. #others)
local lines = N.TooltipLines(7)
assert(#lines == 3 and lines[1][1]:find('walks', 1, true), 'tooltip lines')
-- the editor
N.Open(Q)
assert(SousouPathNote:IsShown(), 'editor open')
SousouPathNote.edit:SetText('')
N.Save()
assert(C.Notes(7) == nil and not SousouPathNote:IsShown(), 'emptied: note removed')
assert(SousouPath.Share.Stats().notes == 1, 'share stats count notes')
C.Apply(nil, {})
SousouPathDB.contrib = nil; SousouPathDB.sync = nil
""")

run("quest log full with quests outside the route: the route plans again", """
local OFA, Rt = SousouPath, SousouPath.Route
local q = OFA.Data.quests[7]
local ctx = setmetatable({ level = 12, completed = {}, active = {}, ignored = {}, logMax = 20, logUsed = 20 }, { __index = OFA.BuildContext() })
local route = { v = 2, sig = Rt.Signature(), level = 12, toLevel = 13, steps = { { 'pickup', 7, q.P.z, q.P.x, q.P.y, 12, 1, 30 } } }
local why = Rt.NeedsRebuild(ctx, route)
assert(why and why:find('full'), 'full log and a pickup next: rebuild (' .. tostring(why) .. ')')
ctx.logUsed = 19
local w2 = Rt.NeedsRebuild(ctx, route)
assert(not (w2 and w2:find('full')), 'one slot free: not for the log (' .. tostring(w2) .. ')')
""")

run("newer version from another player: one line in the chat, remembered; older: we tell them ours", """
local OFA, V = SousouPath, SousouPath.Version
assert(OFA.VERSION and OFA.VERSION ~= '0', 'version read from the .toc: ' .. tostring(OFA.VERSION))
assert(V.Newer('1.0.13', '1.0.12') and V.Newer('1.1', '1.0.99') and not V.Newer('1.0.9', '1.0.12') and not V.Newer('1.0.12', '1.0.12'), 'version compare')
local sent = {}
C_ChatInfo = { SendAddonMessage = function(p, t, c, who) sent[#sent + 1] = { p, t, c, who } end, RegisterAddonMessagePrefix = function() end }
PRINTED()
V.OnMessage('SousouPath', 'V:9.9.9', 'GUILD', 'Someone')
V.OnMessage('SousouPath', 'V:9.9.9', 'GUILD', 'Other')
local p = PRINTED()
local n = 0
for _, l in ipairs(p) do if l:find('9.9.9', 1, true) and l:find(OFA.VERSION, 1, true) then n = n + 1 end end
assert(n == 1, 'one notice per session: ' .. table.concat(p, ' / '))
assert(SousouPathDB.newest == '9.9.9', 'remembered for the next logins')
V.OnMessage('SousouPath', 'V:0.0.1', 'GUILD', 'Oldie')
V.OnMessage('SousouPath', 'V:0.0.1', 'GUILD', 'Oldie')
assert(#sent == 1 and sent[1][3] == 'WHISPER' and sent[1][4] == 'Oldie' and sent[1][2] == 'V:' .. OFA.VERSION, 'older version: we whisper ours once')
V.OnMessage('Other', 'V:9.9.9', 'GUILD', 'X'); V.OnMessage('SousouPath', 'hello', 'GUILD', 'X')
SousouPathDB.newest = nil; C_ChatInfo = nil
""")

run("nameplate names hidden by the game (secret values): no marker on them, no errors", """
local OFA = SousouPath
local SECRET = setmetatable({}, { __tostring = function() return '<secret>' end })
issecretvalue = function(v) return v == SECRET end
local plates = {}
local oldName = UnitName
UnitName = function(u) if u == 'player' then return 'Me' end return SECRET end
C_NamePlate = { GetNamePlateForUnit = function(u) plates[u] = plates[u] or CreateFrame('Frame'); return plates[u] end,
  GetNamePlates = function() return {} end }
local cv = { nameplateShowFriendlyNPCs = '0' }
local oldG, oldS = GetCVar, SetCVar
GetCVar = function(k) return cv[k] end; SetCVar = function(k, v) cv[k] = v end
OFA.Marks.Set({ ['Archmage Angela Dosantos'] = { z = 139, x = 75, y = 53 } }, {})
FIRE('NAME_PLATE_UNIT_ADDED', 'nameplate1')
FIRE('NAME_PLATE_UNIT_ADDED', 'nameplate2')
assert(not (plates.nameplate1 and plates.nameplate1.sousouMark and plates.nameplate1.sousouMark:IsShown()), 'no mark')
UnitName = oldName; issecretvalue = nil; C_NamePlate = nil; GetCVar, SetCVar = oldG, oldS
""")

run("texts in every language: wizard, window, box, options, commands without errors", """
local OFA = SousouPath
local expect = { itIT = 'Parla con', deDE = 'Sprich mit', frFR = 'Parlez', esES = 'Habla con' }
for _, code in ipairs({ 'itIT', 'deDE', 'frFR', 'esES' }) do
  SousouPathDB.lang = code; OFA.ApplyLanguage()
  STATE.level = 3; STATE.mapID = 1429; STATE.x = 0.48; STATE.y = 0.42; STATE.completed = {[783] = true}; STATE.log = {}
  SousouPathCharDB.route = nil; OFA.Route.building = nil; OFA.Guide.snap = nil
  OFA.Recompute(); OFA.Route.Finish(); OFA.Recompute(); OFA.UI.Refresh()
  local t = OFA.UI.VisibleText()
  assert(t:find(expect[code]), code .. ': box in the language: ' .. t)
  local W = OFA.Wizard
  W.Open(); for i = 1, 4 do W.Go(i) end
  if SousouPathWizard then SousouPathWizard:Hide() end
  for _, tab in ipairs({ 'route', 'completed', 'zones', 'dungeons', 'options' }) do
    OFA.Window.Toggle(tab); if not SousouPathWindow.shown then OFA.Window.Toggle(tab) end
    OFA.Window.SelectTab(tab); OFA.Window.Refresh()
  end
  for _, cmd in ipairs({ 'help', 'elite', 'elite', 'dungeons', 'dungeons', 'zone', 'zones', 'style', 'pins', 'marks', 'marks', 'lang', 'skip', 'unskip', 'replan', 'where', 'debug', 'dungeon' }) do
    SlashCmdList.SOUSOUPATH(cmd)
  end
  OFA.Route.Finish(); OFA.Recompute()
end
-- the picker: a language chosen in the options (apply -> reload)
SousouPathDB.lang = nil; OFA.ApplyLanguage()
local reloaded = false
ReloadUI = function() reloaded = true end
local p = OFA.UIKit.langPicker(UIParent, 180)
p.cycle.scripts.OnClick(p.cycle)
p.apply.scripts.OnClick(p.apply)
assert(reloaded and SousouPathDB.lang == 'enUS', 'apply: language saved and interface reloaded (' .. tostring(SousouPathDB.lang) .. ')')
SousouPathDB.lang = nil; OFA.ApplyLanguage(); ReloadUI = nil
-- /sp lang
SlashCmdList.SOUSOUPATH('lang it'); assert(SousouPathDB.lang == 'itIT', '/sp lang it')
SlashCmdList.SOUSOUPATH('lang auto'); SousouPathDB.lang = nil; OFA.ApplyLanguage()
STATE.completed = {[783] = true, [7] = true}; FIRE('QUEST_LOG_UPDATE')
""")

run("names of the game in the client's language (German client)", """
local OFA = SousouPath
local oldLocale = GetLocale
GetLocale = function() return 'deDE' end
local q = OFA.Data.quests[7]
local oldQL = C_QuestLog.GetTitleForQuestID
C_QuestLog.GetTitleForQuestID = function(id) if id == 7 then return 'Säuberung des Koboldlagers' end end
C_TooltipInfo = { GetHyperlink = function(link) if link:find('-197-') then return { lines = { { leftText = 'Marschall McBride' } } } end end }
local oldMap = C_Map.GetMapInfo
C_Map.GetMapInfo = function(ui) if ui == 1429 then return { mapID = 1429, name = 'Wald von Elwynn', parentMapID = 1415 } end return { mapID = ui, parentMapID = 0 } end
OFA.NpcIds['Marshal McBride'] = 197
OFA.Names.Start(); OFA.Names.RunAll()
assert(q.name == 'Säuberung des Koboldlagers' and q.nameEN == 'Kobold Camp Cleanup', 'quest title from the client')
assert(q.s.n == 'Marschall McBride', 'NPC name from the client: ' .. tostring(q.s.n))
assert(OFA.Zones[12].name == 'Wald von Elwynn', 'zone name from the client')
assert(SousouPathDB.l10n.q[7] == 'Säuberung des Koboldlagers', 'names saved for the next session')
-- the texts can stay in another language (Italian UI on a German client)
SousouPathDB.lang = 'itIT'; OFA.ApplyLanguage()
assert(OFA.T('Talk to ') == 'Parla con ', 'texts in the chosen language, names from the client')
SousouPathDB.lang = nil; OFA.ApplyLanguage()
GetLocale = oldLocale; C_QuestLog.GetTitleForQuestID = oldQL; C_TooltipInfo = nil; C_Map.GetMapInfo = oldMap
""")

run("drag", "for _, f in ipairs(frames) do if f.scripts.OnDragStart then f.scripts.OnDragStart(f); f.scripts.OnDragStop(f) end end; assert(SousouPathDB.arrowPos or SousouPathDB.pos, 'posizione non salvata')")
print("saved positions:", lua.eval("tostring(SousouPathDB.arrowPos ~= nil) .. ' ' .. tostring(SousouPathDB.pos ~= nil)"))
run("no automatic Blizzard map pin by default", """
assert(SousouPathDB.waypoint == false, 'map pin option must default to off')
STATE.waypoint = nil
SousouPath.Recompute()
SousouPath.Arrow.Tick()
assert(not STATE.waypoint, 'an automatic Blizzard map pin was set')
SousouPath.Arrow.PointTo({ z = 12, x = 40, y = 60 })
assert(STATE.waypoint, 'the Go button must still mark the map')
""")
print("waypoint:", lua.eval("STATE.waypoint and (STATE.waypoint.ui .. ' ' .. STATE.waypoint.x)"))
leaks = lua.eval("""(function()
  local ok = { SousouPathDB = true, SousouPathCharDB = true, SousouPath = true, OFA_NS = true, SLASH_SOUSOUPATH1 = true,
    SLASH_SOUSOUPATH2 = true, STUB_GLOBALS = true }
  local out = {}
  for k in pairs(_G) do
    if not STUB_GLOBALS[k] and not ok[k] and not tostring(k):match('^SousouPath') then out[#out + 1] = tostring(k) end
  end
  table.sort(out)
  return table.concat(out, ' ')
end)()""")
print("globals created:", leaks or "none")
print("errors:", len(errors)); sys.exit(1 if errors else 0)
