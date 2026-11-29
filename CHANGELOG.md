# Changelog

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
