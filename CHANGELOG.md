# Changelog

## Unreleased
- Code cleanup: removed the one-time updates for players coming from 1.0.3 and 1.0.6 (map pin off, recommended
  path reset), an unused compatibility hook, an unused texture (`Media/vfade.tga`) and an unused data file
  (`tools/xp_by_level.json`).

## 1.0.17
- **Escort quests timed for real**: an escort was counted like a kill quest, so a long walk at the NPC's pace (Tooga
  in Tanaris, 2300 yards) looked cheap and the route could send you there for that quest alone. Escorts now count
  the walk at the NPC's speed with its ambushes, and are done when you are in their area anyway.
- **Teleport: Moonglade only when it helps**: the flight from Moonglade to the druid's capital was counted as 4
  minutes (about 10 in game), so the teleport could beat a direct flight (Feralas to Tanaris through Moonglade and
  Thunder Bluff). It is now timed like every flight, and a class teleport is suggested only when clearly shorter
  than flying there, in the route and in the box.

## 1.0.16
- **New look "Grimoire"**, the same as the Fuck!I forget addon: obsidian with a hint of violet and burnished gold,
  a double gold frame with filigree corners, titles in Cinzel, the open tab in gold. Main window, setup wizard,
  Share data and quest note windows, zone banners, and the on-screen box (style A, now "Grimoire"; Classic WoW and
  Minimal glass stay available).

## 1.0.15
- **Real flight times**: a flight was counted like the walk between the two zones, up to 25 minutes, while real
  flights take 1 to 14 minutes. Flights are now timed by the distance between the flight masters, calibrated on 90
  real flights (gryphon speed, path longer than the straight line, ~4 minutes to reach the flight master and leave
  the one you land at). The route switches continent far less in the middle levels (a human warrior: 12 trips to
  the other continent and back, now 1) and the whole route is 2-8% shorter.
- Times to level checked against a real 1-60 run (a paladin, ~850 quests): the estimate matches level by level
  within about 10% in every level band.
- **Your own zones**: when the zones you picked run out of quests, the automatic widening now tries first the zones
  of the recommended path for your level (all together) and the continents you picked, and keeps a zone it added
  instead of hopping to a new one every few steps. Routes from a custom choice are 8-20% shorter (a human with only
  Kalimdor zones: 124 h, now 100 h). The "+ zones" line lists only the added zones the route really uses.
- With the automatic widening off, a route that ends before 60 now says so: "Your zones end here: add zones".
- The share page no longer stores an empty line (a character that has recorded nothing yet): it says to play a bit
  first.

## 1.0.14
- **The setup wizard opens for a new character again**: it waited only 2 seconds after login, so the Escape that skips
  the intro movie closed it and marked it as done. Now it opens after the movie, and closing it with Escape no longer
  counts as done (only "Skip" and the last step do): it comes back at the next login.
- **No more "the quest giver is not here" indoors**: a giver on another floor (the Deathknell crypt, a tower, an inn)
  has no nameplate though he is there. The check now runs only outdoors; talking to him still checks the quest.
- **No trip to another race's starting area**: "Vile Familiars" is open to every class but warlocks, so it was taken
  for a class quest (they ignore the zone rules) and sent undead to the Valley of Trials at level 2. A class quest is
  now one for one or two classes; the automatic zones never add another race's starting zone.
- **Progress while the route is rebuilt**: the "Recalculate route" button becomes a bar with the percent, and the box
  shows the percent too.

## 1.0.13
**Shared quest facts: the data gets better with every player** (idea from Profession Planner, code of our own)
- While you play, the addon notes a few quest facts with their position: where you accepted a quest (the quest
  giver), where you turned it in, a few spots where its objectives moved on, and a quest giver who was not there or
  did not offer the quest (when you skip it from the popup). Nothing else: no names, no chat, no items, no gold.
- Players with SousouPath find each other in the background (hidden addon whispers to the players you meet, one
  message to your group and guild, contacts passed on) and swap these reports. At most one message per second,
  nothing in combat or in instances. `/sp share` shows the status, `/sp share off` stops it.
- The reports correct the quest data in memory: a quest giver, a turn-in or the objectives of a quest are moved
  where two players agree (your own records always win); a quest that two players could not get, and nobody got,
  leaves the routes. Received reports are checked strictly and never run as code.
- tools/merge_reports.py merges the reports into Data/Community.lua for the next version, so new players start with
  the corrections.
- **Share data** button (bottom right of the window, or `/sp share`): a window in the SousouPath style with the
  page where to post (https://sousoupath-share.sousoupath-wow.workers.dev, no account needed) and your quest facts in
  one line already selected, to copy with Ctrl+C and paste there; what the line holds (quest givers, turn-ins,
  objective spots, quests not offered, notes); "I shared this" once posted. Next to the button: "Community data: N
  players". tools/merge_reports.py reads those lines too.
- **Quest notes**: every quest in the Route and Completed tabs has a note button. Write a line for yourself and the
  others ("the giver walks around the camp", "loot the crates behind the tent"): it travels with your quest facts,
  and the other players' notes show in the quest tooltip and in the note window (up to 5 per quest, one line, no
  colors or links). tools/merge_reports.py lists the new notes to read before a release and leaves out the ones in
  tools/notes_blocklist.txt.
- A reminder in the chat, at most every 2 days, when you have recorded new facts since you last shared, with a
  [Share it] link (`/sp share remind off` to turn it off).

**The addon learns from how you play** (saved per character, nothing sent anywhere)
- XP from mobs: how much XP your kills give compared with your quests (rested XP left out). The route uses it to know
  when you level up, instead of a fixed guess (mobs = 80% of the quest XP), from about 30k quest XP on.
- Your pace on the route (real time / route time): measured each session and kept. The wizard, the box and the window
  use it from the start of a session, until the pace of the session is measured.
- `/sp debug` shows what was learned.

**Smarter route** (ideas from the leveling guides, rules of our own)
- **Grind a small gap**: when the best next quests are in another zone and only the last part of a level is
  missing (up to 35%, at most 15 minutes), the route has you kill mobs of your level right there until the level
  ("Kill <mob>" / "Grind to level N"), if that gives more XP per hour than the trip. Once per level.
- **Death skip up to level 10** (no resurrection sickness yet): when the graveyard nearest to you is much closer to
  the next stop, the box says "Faster: die and release, you come back at the graveyard near the stop", and the
  route counts it. Graveyards from the spirit healers of the database (84 in 43 zones).
- **Merchant stops more often at the start** (small bags): every 30 minutes below level 10, 50 below 20, then 75.
- **One class quest city**: when your class has a quest for that level in your zones (e.g. warriors' Bartleby in
  Stormwind), the same training in another city outside your zones (Vejrek in Ironforge / Dun Morogh) is left out.
  No more back and forth Ironforge - Dun Morogh at level 10 for a human.
- **Fewer pointless trips, for every race and class**: a new check (tools/audit_routes.py) builds the whole 1-60
  route and lists short visits between two stays in the same zone, short stays on the other continent, zones not
  chosen and long legs. From what it found:
  - the class trainer is looked for only on your continent (no boat to Theramore to train);
  - the route stays on its continent unless the other one is clearly better (twice as much XP per hour);
  - only the 3 zones with the most XP left (plus yours) can start a group of quests: with many zones of the same
    levels chosen, the route no longer hops between them for one or two quests each (e.g. an orc warrior: 16 trips
    to the other continent and back on a 1-60, now 7).

## 1.0.12
**New version notice**
- The players with SousouPath in your guild or group tell each other their version (addon messages, nothing in
  the chat). When someone has a newer one, one line in the chat: "A newer version (x) is available on CurseForge.
  You are using y." Once a session, and again at the next logins until you update.
- The version in the window footer comes from the addon itself (no longer written by hand).

**Elite quests**
- The addon now knows which quests need you to beat elites: an elite to kill, or spots guarded by elites (e.g.
  "When Smokey Sings, I Get Violent": every Plaguewood building has its elite protector). 170 quests
  (tools/make_elite.py, from the mobs of the database).
- The option is now **Group elite quests**. Off (default): those quests come only once you outlevel their elites by
  4 levels, so the easy ones are still in, the group ones are not. On: all of them (you play in a group).
- Route times grow a little (~+8 h on a whole 1-60): the hours of the group quests were counted as if you could do
  them alone.

**Is the quest really offered? Checked in the game, for every quest**
- At the quest giver of the step, if he is not there (nobody with his name around you for a few seconds, e.g.
  Orthas, who appears only when you kill a Slack-Jawed Ghoul) or he is there but does not offer the quest (a
  requirement the database does not know), a popup asks to skip it: it leaves the route (Options: "Restore ignored
  quests and dungeons" brings it back). Works for any quest at any level, no list to keep by hand.
- When something you did unlocks quests the route did not count on (a reputation tier, a quest turned in outside
  the route), a popup asks to recalculate the route.
- World PvP and event quests (objectives with an internal placeholder name, e.g. the Eastern Plaguelands tower
  captures of Emmisary Whitebeard, Silithus dust) are never in the route.

**Your zones, strictly**
- A quest is suggested only if its objectives and its turn-in are in your zones too (or a capital), not just its
  quest giver: e.g. "Toxic Horrors" is given in Winterspring but done in Felwood, so with Felwood not chosen it is
  not on the route. Dungeon and class quests are the exception.
- The same for quests already in your log: one in a zone you did not choose, or with elites you cannot beat alone,
  is shown as "not on your route" instead of sending you there.

**Fixes**
- Quest data brought up to date with QuestieDB 1.1.7 for 943 quests already in the addon (until now only the new
  quests had been added): prerequisites, classes, races, minimum levels, mutually exclusive quests and positions.
  E.g. "Oh No Ye Don't!" is offered after "Oi!" is turned in (and only to paladins), no longer together with it.
- "Send Me On Me Way" and "A Thane's Gratitude" (paladins, Eastern Plaguelands) come after "A Wee Bit O'
  Necromancy" (Stratholme): the Rotting Dwarf Corpse offers nothing before. The database lacks this link, so the
  addon has its own small list of corrections (Data/Fixes.lua).
- Quest log full with quests outside the route (picked up on your own, or not in the database): when the next step
  is a pickup, the route is planned again around it (what to abandon, in which order). Before, it kept telling you
  to accept quests that no longer fit.
- Time to level, steadier and the same everywhere: the box and the window (now written the same way, "3h 30m")
  take the route's own time, adjusted by your pace on the route, measured over the last 45 minutes (from 15
  minutes of play; the step you are on counts at the route's speed until it takes longer than expected, so a long
  kill quest does not look like "no progress"). Before, the box used the XP/h of the last minutes: XP comes in bursts (a batch of turn-ins,
  then a long kill quest), so the time jumped from 1h 20m to 4h in a few minutes, and the window said another thing.
  The route's time is read from the XP you really still need (the route's turn-ins to come, mobs included), not
  from the level the route expected you to have by now (it said "9m to lvl 60" with 17% of the level to go).
- **Wrong positions in Stormwind, Redridge Mountains, Mulgore and Eastern Plaguelands**: Forever redrew the maps of
  these four zones, and the database already has their new coordinates; the addon converted them a second time, so
  NPCs, objectives and services were off (in Eastern Plaguelands by about 500 yards: "Talk to Caretaker Alen" while
  standing next to him). All their coordinates are now the ones of the game. Your saved route is built again once.
- The route no longer sends you to endgame reputation quests at level 55-60 (e.g. "The Elemental Equation" from
  Archmage Angela Dosantos, the other Argent Dawn Naxxramas quests, Ahn'Qiraj and Cenarion Council quests,
  quartermasters): they are not leveling quests, and their NPCs may not be in the world.

**Service stops**
- The route now sends you to your **class trainer** when new spells are waiting: at the trainer of your class the
  route passes by, and if none is on the way, after 4 levels to the one with the cheapest detour (a capital too).
  You never fall behind by more than 6 levels. The box says `Talk to <trainer>` / `Train your new spells`; it ticks
  when you open the trainer window (a profession trainer does not count).
- About every 75 minutes of play, a stop at a **merchant who repairs** where the route passes by: sell the loot,
  repair, buy food and water (and arrows for hunters).
- The times of the route (box, window, wizard) include these stops: about +3.5 h on a whole 1-60, time you spent
  anyway, now counted.

**Languages**
- The texts of the addon (wizard, box, window, options, arrow, chat messages) are now in English, Italian, German,
  French and Spanish. "Language of the texts" in the options (also in the wizard and in Options > AddOns, or
  `/sp lang auto|en|it|de|fr|es`): "Auto" follows the game client, or pick one, e.g. Italian texts with an English
  client. The change applies after a reload ("Apply" does it).
- The names of the game (quests, NPCs, items, zones, class teleports) always follow the game client, so they match
  what you see in the game: on a non-English client they are read from the game itself, a few at a time, and saved
  for the next sessions. Before, they were always in English (the quest database is in English).
- On a non-English client the NPC and mob markers now work too (they compare the names in the client's language).
- Buttons and tabs: a longer translation is cut with "..." instead of spilling out.
- Options > AddOns > SousouPath: the language choice is under the box style; the buttons no longer overlap the
  last switch ("Markers on NPCs and mobs").

## 1.0.11
**Game client protections**
- Fixed a Lua error ("attempted to index a table that cannot be indexed with secret keys", Marks.lua): the game can
  hide the names of the units on nameplates from addons. Those nameplates now just get no marker. The same care
  for the other values the game may hide (your facing, your position, spell casts): no error, the arrow shows the
  distance only, the Hearthstone step ticks with the next step.

**Consistent times**
- The time to the next level in the box now comes from the whole route, like the wizard and the window. Before,
  it was guessed from the first steps shown: with many quick turn-ins at the start (e.g. 30 quests in the log) the
  box said "2h 43m to lvl 60" right after the wizard said "~6 h". Now they agree; once your real pace is measured
  (a few minutes of play, no "~"), the box uses your pace.
- The wizard, the window and the box all count the time until the level is reached (the turn-in that levels you
  up), not until the last step of the route.
- Box rows: a long NPC name no longer runs into the distance on the right ("Archmage Angela553 yd NW"): the room for
  the distance is measured, and a too long text is cut with "...".

## 1.0.10
**Quests started by an item**
- Quests that start from an item you loot or find (e.g. Croaky's Head, Elmpaw's Head, Cortello's Riddle, The
  Admiral's Orders) are now part of the route when the item comes from a known place: a named creature or an object
  (a bottle, a chest). The box says "Kill Croaky" / "Open Half-Buried Bottle", then "Loot <item> and use it": the
  quest item button shows the item as soon as it is in your bags. 41 quests; before they were never in the route.
  Items that drop at random from many creatures, and rares that are not always there, are left out.
- When the item comes from an elite, the quest counts as an elite quest (only with "Include elite quests").

**Data**
- Quest data updated to QuestieDB 1.1.7 (Forever): 56 new quests (Riverglades, Stranglethorn, Tanaris,
  Moonglade, "Swift as the Wind"...), 115 more quests with a usable quest item, new vendors.
- Recommended paths computed again with the new data.
- Fixed: a "Unlock the flight point" step could show a time before the step that comes before it.

## 1.0.9
**Performance**
- The route build no longer freezes the game: it runs in slices of about 8 ms per frame (25 ms while the wizard
  shows its spinner, where you are waiting for it), also inside a single long plan. Before, one plan could block a
  frame for up to half a second, several times during a build (in the wizard and at every recalculation).
- Plans of the box or of a recalculation that run between two slices no longer disturb the build (it keeps its own
  state): same route as before, measured.
- The box no longer redraws every second while you stand still (in town, AFK): only when you move or something
  changes. Less work and less memory churn.
- The Hearthstone tracking listens to your own spells only, not to every cast around you.
- Measured on a level 30 character (853 quests done, 20 in the log): box redraw 0.2 ms, arrow 0.01 ms per frame,
  full recalculation of the box 14 ms (only after quest or zone events), worst frame of a route build 16 ms.

## 1.0.8
**Quest log and logic fixes**
- The quest log was counted wrong: quests not in the database were counted twice (e.g. "Quest log 41/40" with 38
  real quests). With the count over the limit, the route could only abandon quests: it told you to abandon quests
  still worth doing (e.g. the Un'Goro pylons at level 58). Fixed: the count is right, and a log already over the
  limit no longer blocks the steps that finish quests; the route abandons only grey quests, or, if nothing else
  can be done, the lowest ones.
- The box section under the step is now "In your quest log": quests of your log the route never finishes (e.g. a
  dungeon quest when the route has no dungeon run) say "dungeon not in your route" / "not on your route" and come
  last. Before it was called "Later on the route" even for quests that were not.
- When the route has its own "Quest log full: abandon" steps coming, the generic "Quest log 39/40" line is not
  shown too (one instruction, not two).

**Arrow: it no longer disappears**
- Steps in another zone reached by boat, zeppelin or skycutter: the arrow takes you to where you board it, now for
  every transport of the route: Stormwind Harbor (boats to Darkshore and Menethil), the zeppelin towers outside
  Orgrimmar and Undercity (also when you are inside the city), Grom'gol, Steamwheedle Port in Tanaris (boat to
  Riverglades), Powderfuse Port, Menethil, Auberdine, Rut'theran, Southshore, Theramore, Ratchet, Booty Bay and the
  Zephras Isle skycutters. Positions from the quest database (dockmasters, zeppelin masters, boat captains).
  At the pier: "Take the boat / zeppelin / skycutter - to <zone>".
- When no boarding point is known (the tram, the skycutter back to Zephras), the arrow writes the whole trip
  ("skycutter to Stormwind City, then boat to Darkshore") instead of an empty frame.
- Inside a cave, a building or a district with its own map (e.g. a mine), your position is taken from the zone
  around it: the arrow keeps pointing (before: no arrow until you came out).
- "Use your Hearthstone" and "Abandon <quest>" steps: the arrow shows the instruction (before it disappeared).
- With the box collapsed, the arrow still follows the steps; after hiding and showing the box it comes back at once.

## 1.0.7
**Route**
- The route is now built once and followed like a written guide. It is created when you choose your zones (the
  wizard spinner), saved per character, and in game each step ticks when the game confirms it, also if you do it
  out of order. It no longer changes after every quest.
- It is rebuilt only when needed: you change zones or route options, you skip a stop, the next quest is not offered
  to you, your level is 3+ levels away from what the route expected, or you press "Recalculate route" in the window
  (or type /sp replan). The box shows "Recalculating your route..." meanwhile.
- If a quest of the route is not in the state it expected (items lost, quest abandoned), the box shows what is
  really missing (pick it up again, or its objectives) before the turn-in.
- Clear the area before leaving: quests offered where you stand are picked up at once, and the quests near you are
  done before a far trip when they yield almost as much. No more walking away and coming back for them.
- Time to the next level comes from the route: it knows which turn-in levels you up and when you get there.
- Second optimization pass: once the route is built, its stops (and whole excursions of up to 8 stops) are
  reordered to cut the back and forth, keeping quest order, chains, levels and the quest log limit (13-17% shorter
  routes). The wizard shows "shortening the trips..." while it works; the game never freezes.
- **Recommended path computed by the route builder**, not written by hand: for each race (Skyborne for both
  factions) the whole 1-60 route was built with every zone of the faction it can use, and the zones that route
  really uses are the recommended path (other races' starting zones left out). It is much faster than the old
  hand-written paths: estimated 1-60 times, old path -> new path (realistic travel, see below): Human ~135 h ->
  ~85 h, Orc ~132 h -> ~94 h, Night Elf druid ~127 h -> ~87 h, Undead warlock ~131 h -> ~99 h, Skyborne ~135 h ->
  ~87 h. The path is longer (24-28 zones) but the route takes only the best quests of each zone. Example: a human
  goes from Elwynn to Darkshore, Ashenvale and the Wetlands instead of Westfall. Since outdoor quests now win more
  often, the route has fewer dungeon runs (they stay in when they are worth the time).
- **Update from an older version**: once per character, the zones are reset to the new recommended path, the
  route is rebuilt and the setup wizard opens to show it (you can change the zones there). Box style, positions
  and the other options are kept. Characters at level 60 are not touched.
- **Realistic travel**: flights only to zones you have already been to (where your completed quests were, plus
  where you are); the route learns new flight points as it goes. Before, it could fly anywhere from level 1.
  Each time you open a flight master's map, the flight points you really know are read and saved per character
  (the game shows them only there): the next route build uses them. The wizard suggests going to the nearest flight
  master first ("Show the way" points the arrow there) only when it is worth it: you probably know flights already
  (level 15+, or quests done outside your starting zone) and the flight master is about 3 minutes away or less.
  It confirms when the flights are read. When
  you open a flight master later and it shows flights the route did not count on, the box shows "New flight
  points: recalculate the route" (click to recalculate, x to dismiss).
- **Travel network completed** with the official Forever routes: boats Menethil - Southshore - Auberdine and
  Menethil - Theramore, zeppelin Undercity - Grom'gol, Steamwheedle Port (Tanaris) - Powderfuse Port (Riverglades),
  Mount Hyjal on foot from Winterspring.
- **Flight points in the route**: the first time the route goes into a zone with a flight master of your faction
  whose flight point you don't know, it adds "Talk to <flight master> - Unlock the flight point" at the moment of
  that visit with the smallest detour. The route counts on that flight point for the trips that follow; the step
  ticks when you open the flight master's map. About 25 flight points over 1-60, ~15 minutes in all.
- **Class teleports** in the travel times and in the box: mages use Teleport: Stormwind / Ironforge / Orgrimmar /
  Undercity from level 20 and Darnassus / Thunder Bluff from level 30; druids from level 10 use Teleport: Moonglade
  and the Nighthaven flight to their capital for any long trip (before: only for trips to Moonglade). When it beats
  the trip, the box says "Teleport: Stormwind, then to Westfall".
- **Hearthstone**: the route tells you to set your Hearthstone at an inn when it will come back there after a long
  trip ("Set your Hearthstone here"), and to use it for that trip back ("Use your Hearthstone": the quest item button
  shows the stone). It respects the 1-hour cooldown (if the server ever changes it, the real one is read from the
  game the first time you use the stone) and is used only when it saves at least 3 minutes. Saves ~2-3 h on a 1-60 route. The steps tick by themselves
  when the game says your home changed or you cast the stone.
- **Full quest log**: when the log is full of quests that are no longer worth it (grey, or out of the way) the
  route says which ones to abandon ("Quest log full: abandon ..."), instead of getting stuck. An abandoned quest is
  not proposed again. Before, some careers (e.g. dwarf rogue) stopped at level 46 with the log full.
- Fixed: during the route build, every plan after the first counted the quest log as it was at the start.
- Quests one level above the usual limit join a group in their own area (they never start a trip): the quests of
  one place are done in one visit, not two.

**Box**
- Only the last 2 completed steps keep their tick; older ones leave the list.
- New "Later on the route" section: the quests already in your log, with their next objective and counter, or
  "turn in" when complete.
- No more double verbs in objectives (e.g. "Find Aamelia Windfield" instead of "Kill Find Aamelia Windfield").
- Objectives that the game already writes as an instruction ("Carry Fillion Flamebreeze to safety") get no extra
  verb (before: "Kill Carry...").
- Objective verbs follow what the game says: an item is "Collect", a creature is "Kill", even when the game lists
  the objectives in another order than the quest database (before: "Kill Ripe Stormapple").
- The icon circles of two rows no longer touch.
- No more stop counter and arrows (< 1 / 47 >) in the box header: the route is fixed and the box always shows the
  stop you are on. The whole route is in the window.

**Markers and arrow**
- Markers over the NPCs and mobs of the step you are on: a star over the NPC to talk to (quest giver, turn-in,
  innkeeper, flight master) and a skull over the mobs to kill. They sit on the nameplates, so they show when you
  are close; an NPC is marked only near the coordinates the route has for it (not a namesake elsewhere). Friendly
  NPCs have no nameplates by default: while you are near the NPC of the step, out of combat, the friendly NPC
  nameplates are turned on, and put back as they were when you walk away (also after a /reload). Switch
  "Markers on NPCs and mobs" in the options (or `/sp marks off`) to turn it off.
- Arrow toward a step in another zone reached by a transport: it now points to where you board it (e.g. the
  High Order dock in Valanaar for the skycutter to Stormwind, Stormwind Harbor for the boat to Darkshore,
  Powderfuse Port in Riverglades; Menethil, Auberdine, Rut'theran, Southshore,
  Theramore, Ratchet, Booty Bay docks; Durotar, Tirisfal and Grom'gol zeppelin towers), "Take the skycutter" when you
  are there. Before, on Zephras Isle and other separate maps it showed no arrow, only "Go to Darkshore". When no
  point is known, it writes the whole trip ("skycutter to Stormwind City, then boat to Darkshore").
- Arrow on an area with several spots (the quest's circle on the map): anywhere within 60 yards of one of its
  spots is "Search here - You are in the area". Before, it kept telling you to walk to one spot while you were
  already in the area. Outside the area it points to the nearest spot; a click still picks another spot.

**Quest items**
- New button next to the box to use the quest item of the step you are on (a net, a swatter, a totem...), without
  opening your bags. It appears only for items you have that really have a "Use:" effect; it changes only out of
  combat, as the game requires. Can be turned off in the options ("Quest item button").

**Zones**
- New zones: Riverglades (36-44, Powderfuse Port, reached by boat from Tanaris or on foot from Redridge, Burning
  Steppes, Swamp of Sorrows and Badlands) and Mount Hyjal (55-60, from Winterspring), with their quests.
- Innkeepers of Zephras Isle, Riverglades and Mount Hyjal in the services (nearby innkeeper, Hearthstone steps).

**Dungeons**
- Official level ranges for the Forever dungeons: Hall of Thanes 13-18, Ruins of Lordaeron 15-20, Excavation Site
  24-29, City of Dalaran 28-33 (before: guessed from their quests, e.g. 9-18).
- Dungeons with the entrance inside the other faction's capital (e.g. Ragefire Chasm for the Alliance, Hall of
  Thanes for the Horde) are no longer listed, suggested or put in the route.
- The "Recommended now" badge no longer overlaps the Entrance button.
- Options tab: the option cards no longer overlap (two columns of six).

**Window and wizard**
- The Route tab lists the whole route still to do, up to level 60 (before: only the next ~40 stops), grouped by
  level like an accordion: your level is open, the others are closed with their stops and zones; a click opens them.
- The route list says what to do for each objective ("Kill", "Collect", "Use", "Go to") instead of a generic
  "Complete", which looked like a finished quest next to the Completed tab.
- "Recalculate route" button in the Route tab; the summary shows the hours left to the end of the route and the
  zones the route added by itself.
- The wizard warns you when you pick another race's starting zone (e.g. Teldrassil for a Skyborne): the trip is
  long and some quests there are for that race only. You can keep it.

## 1.0.4
- The automatic Blizzard map pin on the current step is now off by default: the game's own quest areas stay on the
  map and the arrow with its radar guides you. You can turn the pin back on in the options; the "Go" buttons still
  mark the map when you click them.

## 1.0.3
- Skyborne support: Zephras Isle (their starting island) is now in the route, with its 132 quests from the Questie
  Forever database. The recommended path starts there, then continues from Stormwind (Alliance) or Mulgore (Horde).
  Zephras Isle is offered only to Skyborne characters.

## 1.0.2
- New Forever races (Skyborne): the recommended path is now the classic path of your faction from level 10,
  instead of every zone.

## 1.0.1
- Race detection reads the english race name first (works on clients without a numeric race id).

## 1.0.0
- First public release.
- Route: class quests up to level 30 (abilities) weigh more; druids travel to Moonglade with the teleport.
- Route without dungeons: the outdoor quests of dungeon chains (e.g. the Hinterlands ones before Zul'Farrak) are now planned.
- Fixed the travel links of Silithus.
- Code cleanup: unused functions and leftovers removed.
- License file added (GPL-3.0, quest data from Questie).
