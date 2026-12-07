# SousouPath v1.0.15 - leveling route for WoW: Forever

Pick the zones you want to level in, from 1 to 60: SousouPath builds the best route (XP/time) **once**, saves it, and
you follow it like a written guide. No modes: **class** quests and **dungeons** are part of the route by default, even
outside the chosen zones, because they give a lot of XP.

## Languages
The texts of the addon are in English, Italiano, Deutsch, Français and Español: "Language of the texts" in the
options (or `/sp lang auto|en|it|de|fr|es`). "Auto" follows the game client; you can pick another one (e.g. Italian
texts with an English client). The names of quests, NPCs, items and zones always follow the game client, so they match
what you see in the game.

## Installation
Copy the `SousouPath` folder into `World of Warcraft\_forever_\Interface\AddOns\` and type `/reload`.

## First start: setup wizard (4 steps)
Welcome with your character, **Zones**, Options, **Your route**: a spinner while the route 1 -> 60 is built (one piece per
frame, the game does not freeze), then a summary: estimated hours to 60, quests, dungeon runs, zones, the path zone by
zone with the levels where you spend most of the time, and the first steps. In the Zones step pick **all the zones of your path to 60**
(not just those for your current level): the addon orders the route by XP/hour by itself, moving from one zone to the
next as you level. Zones are **multi-selectable banners** (full-card zone illustration, name, continent, level range;
selected = gold border and tick) in an **accordion** by the zone's typical level (the center of its range): 1-20,
20-30, 30-45, 45-60. `Use the recommended path` preselects a 1-60 path for your race. Nothing is saved until you
press *Finish*. `/sp wizard` runs it again. The wizard starts on the first login of **every character**: zones, ignored quests and route
choices are saved per character; box style, pins and positions are shared by the account. Zones whose whole level range
is below your level are not offered (a level 57 sees only the zones still useful). If you pick another race's starting zone (e.g. Teldrassil
for a Skyborne) the wizard warns you: the trip is long and some quests there are for that race only; you can keep it.

## How the route works
- **Built once, then followed**: the route 1 -> 60 is built when you choose your zones (the wizard spinner) and saved
  per character. In game a step ticks when the game confirms it, also if you do it out of order; the route does not
  change after every quest. It is rebuilt only when: you change zones or route options, you skip a stop, the next
  quest is not offered to you, your level is 3+ levels away from what the route expected, or you press
  **Recalculate route** (window) / `/sp replan`. Quests unlocked by reputation and dungeon chains are already in it.
- **Second optimization pass**: when the route is built, its stops and whole excursions are reordered to cut the
  back and forth (quest order, chains, levels and the quest log limit are kept). Routes are 13-17% shorter.
- **Recommended path**: computed with the route builder (tools/make_paths.py): the zones a whole 1-60 route really
  uses when it may pick any zone of your faction. Estimated 1-60: ~95-105 h depending on race and class (service stops included, no group elite quests).
- **Flight points**: on the first visit of a zone with a flight master you don't know, "Unlock the flight point"
  is a step of the route (where it costs the smallest detour).
- **Class teleports**: mages (capitals from level 20, Darnassus / Thunder Bluff from 30) and druids (Moonglade from
  10) are routed through their teleports when faster; the box says which one to cast.
- **Hearthstone**: "Set your Hearthstone here" at an inn the route comes back to after a long trip, "Use your
  Hearthstone" for the trip back (the quest item button shows the stone). Cooldown respected (read from the game).
- **Service stops**: your class trainer when new spells are waiting (where the route passes by; if none is on the
  way, after 4 levels it goes to the one with the cheapest detour, never more than 6 levels behind), and a merchant
  who repairs about every 75 minutes of play (sell, repair, food and water, arrows for hunters). The times of the
  route include them (about +3.5 h on a 1-60).
- **Grind and death skip**: kills mobs to fill the last bit of a level when the next quests are far away; up to
  level 10, dying and coming back at a graveyard near the next stop when it is faster (no penalty at that level).
- **Shared quest facts**: where quest givers, turn-ins and objectives really are, and quests that are not offered,
  noted while you play and swapped with the other SousouPath players you meet; two players who agree correct the
  data for everyone (`/sp share`, `/sp share off`). No names, chat, items or gold are shared.
- **Quest notes**: a note button on every quest of the window; your notes travel with your quest facts and the other
  players' notes show in the quest tooltip.
- **Learns from how you play**: the XP your kills give (compared with your quests) and your pace on the route, per
  character: the route and its times fit your class and your way of playing (`/sp debug` shows them).
- **Elite quests**: quests with elites to beat (an elite objective, or spots guarded by elites like the Plaguewood
  buildings) are in the route only once you outlevel those elites by 4, or always with "Group elite quests" on.
- **Clear the area before leaving**: quests offered where you stand are picked up at once, and the quests near you
  are done before a far trip when they yield almost as much (no walking away and coming back).
- **Hubs**: at a place with many quests it picks them **all up together**, then does the objectives in the
  surrounding areas in an optimized loop (nearest neighbour + 2-opt), then the turn-ins.
- **Class quests**: high priority (also in cities or in zones near the chosen ones); those up to level 30 teach
  abilities (forms, totems, pets, stances) and weigh even more. Druids use Teleport: Moonglade.
- **Dungeons**: quests, pre-chains and the dungeon run inside the route, even outside your zones; including the new
  Forever dungeons (Hall of Thanes, Ruins of Lordaeron, Excavation Site: Wetlands, City of Dalaran). They need a
  group: turn them off with the "Dungeon quests" toggle (window, options, `/sp dungeons off`).
- **Real XP** per quest (traces observed in Forever); for quests in your log the reward read from the game is used.
- **Finish where you are**: it stays in a zone as long as what is left there yields at least 45% of the best bundle
  elsewhere; turn-ins in other zones are held back and done when you pass by; a zone with 1-2 quests counts less
  than a rich one; a dungeon is a single trip with all its quests.
- Travel: mount from level 40 (+60%), boats and zeppelins of Forever, flights only to zones you have already been
  to (the route learns them as it goes). The flight points you really know are read when you open a flight
  master's map and saved per character; until then they are guessed from your completed quests. The wizard
  suggests visiting the nearest flight master first when you probably know flights (level 15+ or quests outside
  your starting zone) and it is close; later, flights the route did not count on show a
  "recalculate" line in the box. **Expands zones by itself** when
  the chosen ones run out or yield too little (your selection is not changed).
- It never suggests quests that are too high (max level + 2), quests of another faction/race/class, events,
  professions, raids.
- **Reputation quests**: offered only when you have the reputation (read from the game). The route also counts the
  reputation you earn on the way, so a quest that unlocks later in the route is added at the right moment.
- **Items from vendors** ("Dry Times" drinks, thread...): the objective becomes `Buy ...` and points to the vendor.
- **Quest log**: the route never fills the log beyond the game limit (20), counting the quests already there (also old
  ones and quests outside the database). When the log is full of quests no longer worth it (grey or out of the way),
  the route says which ones to abandon (`Quest log full: abandon ...`) and does not propose them again.
- **Materials** (crafted items, auction house, fishing, e.g. Hillman's Cloak, potions): the quest is planned only if
  you already have the item (bags or bank); the route updates when you get it.
- **At level 60 the addon turns off**: that is not its purpose.

## Guide box and arrow (lightweight)
Three styles, chosen in Options (window `/sp` > Options, or Options > AddOns > SousouPath) or with `/sp style A|B|C`:
**A Night** (default: rounded night-blue card, soft shadow, gold accents, counters in pills), **B Classic WoW**
(dark parchment, gold double frame, quest-log font and checkboxes, purple XP bar with ticks), **C Minimal glass**
(see-through card, big names, a thin progress bar under each objective). Only the look changes, not the content.

The box shows **one step at a time**, like a guide: one NPC, or one area with its objectives, or one dungeon.
- **Header**: zone and levels (click = collapse/expand), **...** = menu. The box always shows the stop you are on.
- **Step**: one line per action with a checkbox: `Talk to <NPC>` (distance) then `Turn in "..."` / `Accept "..."`;
  or `Kill <mob> 3/10` / `Collect <item> 0/12` with the log counters, the quest name and the distance below.
  Quest names use Blizzard difficulty colors; the current action has the gold bar.
- **Dungeon**: `Enter The Deadmines` (distance to the entrance), then the objectives of its quests with the log
  counters (max 5 lines, the rest as "+N more"); quests not picked up yet show "Pick up ... first".
- **Travel**: if the step is in another zone, one line (`Travel to Westfall (boat) ~6m`).
- **Later on the route**: the quests already in your log, with their next objective and counter.
- **Inn and Hearthstone**: `Talk to <innkeeper>` / `Set your Hearthstone here`, or `Use your Hearthstone`.
- **Trainer and merchant**: `Talk to <trainer>` / `Train your new spells`, `Talk to <merchant>` / `Sell, repair and
  restock`. Ticked when you open the trainer (not a profession one) or the merchant window.
- **Pace**: XP/hour **measured** in the session (`~` = estimate in the first minutes), time to the next level, level bar.
- **... menu**: Skip this step, Mark it on the map, Show nearby objectives (off by default), **nearby services**
  (vendor, repair, innkeeper, flight master, class trainer, bank, mailbox, auction house, stable master: the arrow
  takes you there and then back to the guide), Open the route, Options, Hide.
- **Markers**: a star over the NPC of the step and a skull over the mobs to kill, on their nameplates when you are
  close (friendly NPC nameplates are turned on only near the NPC of the step, then put back). Switch "Markers on NPCs
  and mobs" in the options, or `/sp marks off`.
- **Arrow** detached from the box: distance, action, time on foot; also towards other zones on the same continent.
  Near the target it becomes a ring: **Arrived**, or **Search here** anywhere inside an area with several spots
  (within 60 yards of any of them; click on the arrow = another spot).
- **Shift on a quest name**: where to go (NPC, mob and item areas, turn-in).
- **Map**: the route is drawn as a dashed line through the next steps.

**Lightweight** (measured in Lua 5.1): arrow 0.002 ms per update (30/s), box 0.05 ms (1/s), a kill or a looted item
0.09 ms (only counters are refreshed), route recompute ~20-60 ms and **only** when you pick up, complete or turn in a
quest, level up or change zone. No background work the rest of the time.

## Quest item button
Next to the box: when the step you are on needs an item to be used (a net, a swatter, a totem...), click it there
instead of opening your bags. Only items you have with a "Use:" effect. As the game requires, it changes only out of
combat. Option: "Quest item button".

## Window (`/sp`)
- **Route**, two views (in the sidebar): **Stops** = the numbered itinerary (place to reach and what to do there:
  pick up, complete, turn in) and **By zone** = like the quest log (by zone; first to turn in, then in progress, then
  to pick up). State, quest colored by difficulty, NPC, level, **Go**. Shift on a row = where to go.
- **Completed**: turned-in quests and progress by zone. **Zones** (banners), **Dungeons** (22), **Options**.

## Map, minimap, menu
Quest pins on the map and minimap in the same style as the box (only available now, never grey; one pin with a halo per objective area; tooltip with NPC, `[lvl D]`, XP, instance, text,
reputation). Minimap button: click = hide/show box and arrow; **Shift + right-click opens the route**. Options also
in Options > AddOns > SousouPath.

## Commands
`/sp` (window) `show|hide` (box) `plan` `replan` `skip` `unskip` `zone <names>` `zones` `dungeons [on|off]` `elite`
`dungeon [ignore]` `pins on|off|map|minimap|debug` `minimap on|off` `lock` `arrow reset` `style A|B|C` `menu` `wizard` `where`
`debug` `reset`

## Data
Nearby services: `Data/Services.lua`, from the NPCs and mailboxes of the QuestieDB Forever package
(`python3 tools/extract_services.py <QuestieDB-x.y.z-Forever.zip>`, reads the data without running package code).
Graphics: arrow, ring, icons and zone illustrations in `Media/`, drawn from scratch (`python3 tools/make_media.py`,
`python3 tools/make_zone_art.py`).
Questie/QuestieDB, **Forever** flavor (base + corrections + Forever delta + traces + XP): 3560 quests, ~680 of them
new in Forever, Alliance and Horde, 22 dungeons with pre-chains, uiMapIDs checked against the official file.
Regenerating: from the repository (`python3 tools/export_forever.py <repo> <zip>`) or from the package alone
(`python3 -I tools/baked_to_cache.py <QuestieDB-x.y.z-Forever.zip>`), then `python3 tools/extract.py`.
`python3 tools/extract_extra.py` writes `Data/Extra.lua`: reputation quests and where to get objective items
(vendors / materials), added on top of the quest files.

## Tests (outside the game, Lua 5.1)
- `python3 tests/run.py`: planner, pins, list, phases, class quests, grouping.
- `python3 tests/run_wow.py`: loading with a simulated WoW API, events, commands, wizard and banners.
- `python3 tests/run_journeys.py`: **43 full 1 -> 60 careers**, picking all the path zones at the start (every valid
  race/class, with and without dungeons): zero faction/race/class/prerequisite/level violations; all 40 careers with
  dungeons reach 60.

## In-game checklist
1. Does the wizard start, and do the banners show the zone illustration? (a green box means a file in
   `Media/zones/` is missing) Are the zones grouped correctly? Does the recommended path for your race make sense?
2. `/sp where` in a zone: are the uiMapID and coordinates right?
3. Does the box show ALL the quests to turn in, nearest NPC first? Are the counters the ones in your log?
   Does Shift on a quest name show the right hint?
4. Does a class quest show up in the box/list? No quest that is too high in the box?
5. Dungeons: is the entrance in the right place? (`/sp dungeon`, Dungeons tab)
6. `/sp debug` and `/sp pins debug` if something is wrong.

## Known limits
- **Not verified in the real client**: Blizzard API, frames, arrow, pins, banner rendering.
- Banner images are original stylized illustrations (`tools/make_zone_art.py`). To use your own screenshots:
  replace `Media/zones/<zone ID>.tga` with a 256x128 TGA of the same name and `/reload`.
- Without a group for dungeons the last 1-2 levels need a little grinding (the simulation reaches 58-59).
- Estimated times are indicative (simulation: ~140-180 hours from 1 to 60, probably pessimistic): tunable in
  `Core/Router.lua` and `Core/Scorer.lua`. Links between zones: `tools/extract.py` (EDGES).
- Dungeon weight (mob XP and loot are not in the DB): `dungeonWeight` in `Core/Profiles.lua`.
- Real XP for 89% of quests, the rest is estimated. Money is not in the DB.
- Entrances in zones with an Era -> Forever transform are marked "to verify".
- Quests started by an item are excluded from planning.
