local _, OFA = ...
-- Hand-made corrections to the quest database: links QuestieDB lacks (pre = quests to turn in first, any of them).
-- Only facts of the game, one line each with the reason. Whether a quest is really offered is checked in the game
-- for every quest (Core/Availability.lua), not listed here.
local FIX = {
  -- Orthas, paladin chain (Eastern Plaguelands): Oi! > Oh No Ye Don't! > A Wee Bit O' Necromancy (Stratholme) >
  -- Send Me On Me Way (the Rotting Dwarf Corpse offers it only then) > A Thane's Gratitude (the chest)
  [84330] = { pre = { 84319 } },
  [84414] = { pre = { 84330 } },
  [84332] = { pre = { 84414 } },
}
local Q = OFA.Data and OFA.Data.quests or {}
for id, fix in pairs(FIX) do
  local q = Q[id]
  if q then for k, v in pairs(fix) do q[k] = v end end
end
