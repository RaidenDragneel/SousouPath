local ADDON, OFA = ...
-- Languages of the addon's own texts (the wizard, the box, the options). The names of the game (quests, NPCs,
-- items, zones) always follow the game client instead: they must match what you see in the game (Core/Names.lua).
--
-- T("English text") gives the text in the chosen language: "auto" = the language of the game client, or one chosen
-- in the options (e.g. Italian texts with an English client). Locales/<code>.lua: { ["English"] = "translation" };
-- a missing translation shows the English text.
OFA.Locales = OFA.Locales or {}
OFA.LANGS = {
  { "auto", "Auto (game client)" }, { "enUS", "English" }, { "itIT", "Italiano" }, { "deDE", "Deutsch" },
  { "frFR", "Fran\195\167ais" }, { "esES", "Espa\195\177ol" },
}
local ALIAS = { enGB = "enUS", esMX = "esES" }

local current                 -- the table of the language in use (false = English, nil = not chosen yet)
local function clientLang()
  local c = GetLocale and GetLocale() or "enUS"
  return ALIAS[c] or c
end

-- the language in use: the saved choice, else the client's
function OFA.UILang()
  local c = SousouPathDB and SousouPathDB.lang
  if not c or c == "auto" then c = clientLang() end
  return ALIAS[c] or c
end

-- called when the saved variables are there (ADDON_LOADED) and when the choice changes
function OFA.ApplyLanguage()
  local c = OFA.UILang()
  current = (c ~= "enUS") and OFA.Locales[c] or false
end

function OFA.T(s)
  if current == false then return s end
  if current == nil then
    -- before ADDON_LOADED (a text built while the files load): the client's language
    local t = OFA.Locales[clientLang()]
    return (t and t[s]) or s
  end
  return current[s] or s
end

-- a table of English labels read in the language in use (tables built while the files load: they must not be
-- translated then, the saved choice is not known yet). Indexing only (no pairs).
function OFA.TT(t)
  return setmetatable({}, { __index = function(_, k)
    local v = t[k]
    if type(v) == "string" then return OFA.T(v) end
    return v
  end })
end

-- Strings shared by several files (English keys: read through T when shown).
local EN = {
  no_step = "No step: pick one or more zones (/sp config).",
  take = "Pick up", hand = "Turn in", dungeon_word = "Dungeon",
  deliver_to = "Turn in to: %s",
  group_needed = "%d quests, group needed",
  capped = "Max level reached: SousouPath is for leveling.",
  unsupported = "No supported zone for this race: open /sp config.",
}
OFA.L = setmetatable({}, { __index = function(_, k) local s = EN[k]; return s and OFA.T(s) or nil end })
