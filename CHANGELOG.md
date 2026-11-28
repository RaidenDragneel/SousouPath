# Changelog

## 1.0.5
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

**Box**
- Only the last 2 completed steps keep their tick; older ones leave the list.
- New "Later on the route" section: the quests already in your log, with their next objective and counter, or
  "turn in" when complete.
- No more double verbs in objectives (e.g. "Find Aamelia Windfield" instead of "Kill Find Aamelia Windfield").
- The icon circles of two rows no longer touch.

**Window and wizard**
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
