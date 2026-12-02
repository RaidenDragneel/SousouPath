local ADDON, OFA = ...
-- Service stops, a pass of the route builder (after the flight points, before the Hearthstone):
--   * your class trainer: new spells come every 2 levels. When some are waiting, the route stops at the trainer of
--     your class the first time it passes near one; 4 levels behind, it goes to the trainer with the cheapest detour
--     (up to 15 minutes, any after 6 levels): you never fall behind with your abilities;
--   * a merchant who repairs: about every 75 minutes of play, where the route passes near one (sell what you looted,
--     repair, restock food, water or ammo).
-- Route records: { "train" | "vendor", nil, z, x, y, lvl, bundle, t, nil, NPC name }.
local E = {}
OFA.Errands = E

local TRAIN_SEC, VENDOR_SEC = 60, 60     -- seconds at the NPC
local NEAR_YD = 250                      -- the route passes near the NPC: a stop costs little
local FORCE_LEVELS = 4                   -- levels of spells waiting before going on purpose
local FORCE_SEC = 900                    -- ... if the detour there and back is at most 15 minutes (any, 2 levels later)
local VENDOR_EVERY = 4500                -- seconds of play between two merchant stops (bags fill in about that time)
local VENDOR_LATE = 6300                 -- after this, a merchant a bit off the way is fine too
local LATE_YD = 600

local function pt(r) return { z = r[3], x = r[4], y = r[5] } end

local function list(kind, faction, classID)
  local out = {}
  for _, e in ipairs((OFA.Services and OFA.Services[kind]) or {}) do
    if (e[5] == "AH" or e[5] == faction) and (kind ~= "trainer" or e[6] == classID) then
      out[#out + 1] = { z = e[1], x = e[2], y = e[3], name = e[4] }
    end
  end
  return out
end

-- the nearest NPC of the list to a point (same zone), and its distance in yards
local function nearest(npcs, p)
  local best, bd
  for _, n in ipairs(npcs) do
    if n.z == p.z then
      local d = OFA.Router.dist(p, n)
      if not bd or d < bd then best, bd = n, d end
    end
  end
  return best, bd
end

-- steps: route records in order. opts: { faction, classID, startLevel, trained (level of your last training; default
-- the start level) }. Returns the new records, the total time, the seconds added.
function E.Apply(steps, opts)
  opts = opts or {}
  local R = OFA.Router
  local trainers = opts.classID and list("trainer", opts.faction or "A", opts.classID) or {}
  local merchants = list("repair", opts.faction or "A")
  local out, shift, added = {}, 0, 0
  local trained = opts.trained or opts.startLevel or (steps[1] and steps[1][6]) or 1
  local lastVendor = 0
  E.stats = { train = 0, vendor = 0 }
  local lastZone, lastTry = nil, -99
  local n = #steps
  for k = 1, n do
    local r = steps[k]
    if k % 64 == 0 and OFA.Util.Yield then OFA.Util.Yield() end
    out[#out + 1] = { r[1], r[2], r[3], r[4], r[5], r[6], r[7], math.floor((r[8] or 0) + shift + 0.5), r[9], r[10], r[11] }
    local lvl = r[6] or 1
    local t = (r[8] or 0) + shift
    local nxt = steps[k + 1]
    local here = pt(r)
    R.SetLevel(lvl)
    -- the detour: from this step to the NPC, then on to the next step instead of going there directly
    local function detour(npc)
      if not nxt then return R.travel(here, npc) end
      return R.travel(here, npc) + R.travel(npc, pt(nxt)) - R.travel(here, pt(nxt))
    end
    -- class trainer: spells waiting (an even level reached since the last visit)
    local didTrain = false
    local waiting = lvl > trained and (lvl % 2 == 0 or lvl - trained >= 2)
    if #trainers > 0 and waiting then
      local tr, d = nearest(trainers, here)
      local go = tr and d <= NEAR_YD
      local extra = go and math.max(0, detour(tr)) or nil
      -- behind by a few levels: the trainer with the cheapest detour, also in another zone (checked when the route
      -- changes zone or every few steps, not at every step)
      if not go and lvl >= trained + FORCE_LEVELS and (r[3] ~= lastZone or k - lastTry >= 8) then
        lastTry = k
        local cap = lvl >= trained + FORCE_LEVELS + 2 and math.huge or FORCE_SEC   -- 6 levels behind: go anyway
        local cont = OFA.Zones[r[3]] and OFA.Zones[r[3]].cont
        for _, c in ipairs(trainers) do
          -- on your continent only (a boat to train is never worth it: the next city on your way will do)
          local e = (OFA.Zones[c.z] and OFA.Zones[c.z].cont == cont) and math.max(0, detour(c)) or math.huge
          if e < math.huge and e <= cap and (not extra or e < extra) then tr, extra, go = c, e, true end
        end
      end
      if go then
        extra = extra + TRAIN_SEC
        shift, added = shift + extra, added + extra
        out[#out + 1] = { "train", nil, tr.z, tr.x, tr.y, lvl, r[7], math.floor(t + R.travel(here, tr) + TRAIN_SEC + 0.5), nil, tr.name }
        trained = lvl
        t = t + extra
        didTrain = true
        E.stats.train = E.stats.train + extra
      end
    end
    lastZone = r[3]
    -- merchant: about once an hour, where the route passes by (a bit further when it is long overdue)
    -- small bags at the start: more often (30 minutes below level 10, 50 below 20, then 75)
    local every = lvl < 10 and 1800 or (lvl < 20 and 3000 or VENDOR_EVERY)
    if #merchants > 0 and t - lastVendor >= every and not didTrain then
      local m, d = nearest(merchants, here)
      if m and (d <= NEAR_YD or (t - lastVendor >= every + VENDOR_LATE - VENDOR_EVERY and d <= LATE_YD)) then
        local extra = math.max(0, detour(m)) + VENDOR_SEC
        shift, added = shift + extra, added + extra
        out[#out + 1] = { "vendor", nil, m.z, m.x, m.y, lvl, r[7], math.floor(t + R.travel(here, m) + VENDOR_SEC + 0.5), nil, m.name }
        lastVendor = t + extra
        E.stats.vendor = E.stats.vendor + extra
      end
    end
  end
  local last = out[#out]
  return out, (last and last[8] or 0), added
end
