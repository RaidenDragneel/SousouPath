local ADDON, OFA = ...
local U, S = OFA.Util, OFA.Scorer
local R = {}
OFA.Router = R

local SPEED = 7                      -- yd/s on foot
local PICKUP_SEC, TURNIN_SEC = 10, 10
local R_PICK = 450                   -- yards: nearby pickups/turn-ins are taken together (same "hub")
local R_OBJ = 400                    -- yards: overlapping objectives are done in the same loop
local R_EN_ROUTE = 1000              -- yards: "on the way" pickups relative to the bundle
local MAX_BUNDLE, TOP_SEEDS = 16, 10
local IMMEDIATE_YD = 350               -- turn-ins already complete within this distance of the player: first of all
local HERE_YD = 60                     -- quests offered right where you stand: picked up at once (no detour later)
-- "clear the area before leaving": a bundle that starts near you wins over a far one if it yields at least LOCAL_KEEP
-- of it (a far bundle then comes back to this area later, which is the classic back-and-forth)
local LOCAL_YD, LOCAL_KEEP = 450, 0.75
R.LOCAL_KEEP = LOCAL_KEEP
R.SOLO_ELITE = 4                       -- levels above an elite to beat it alone (elite quests without a group)
-- XP from mobs killed while doing objectives, as a share of quest XP.
-- Only used to simulate levels (when you will level up within the plan). TO TUNE.
R.MOB_XP_FACTOR = 0.8
-- a bundle in another zone must yield at least 1/STAY times the current zone's best to make you leave
R.STAY = 0.45
-- zones with the most XP left that may start a group of quests (plus yours); nil: all
R.FOCUS = 3
-- a bundle on the other continent must yield at least 1/CONT_STAY times the best on yours
R.CONT_STAY = 0.5
-- what a quest whose turn-in is in another zone is worth NOW (the XP arrives when you turn it in)
R.DEFER_CREDIT = 0.6
-- weight of the destination zone's richness: min(MAX, BASE + STEP * quests available there)
R.RICH, R.RICH_BASE, R.RICH_STEP, R.RICH_MAX = true, 0.55, 0.06, 1.25

---------------------------------------------------------------- geography
local function ydPerUnit(z)
  local Z = OFA.Zones[z]
  return ((Z and Z.yd) or 3500) / 100
end

local zoneMemo = {}
local function zoneTravel(a, b)
  if a == b then return 0 end
  if not zoneMemo[a] then
    local dist, done = { [a] = 0 }, {}
    while true do
      local best, bd
      for z, d in pairs(dist) do
        if not done[z] and (not bd or d < bd) then best, bd = z, d end
      end
      if not best then break end
      done[best] = true
      for _, e in ipairs(OFA.ZoneEdges) do
        local u, v, w = e[1], e[2], e[3]
        if u == best and (not dist[v] or bd + w < dist[v]) then dist[v] = bd + w end
        if v == best and (not dist[u] or bd + w < dist[u]) then dist[u] = bd + w end
      end
    end
    zoneMemo[a] = dist
  end
  return zoneMemo[a][b] or 1200
end

-- Journey between two zones: zones crossed, mode and time of each leg (walk/boat/zeppelin/tram)
function R.Journey(a, b)
  if a == b then return { zones = { a }, modes = {}, legs = {}, seconds = 0 } end
  local dist, prev, pmode, pw, done = { [a] = 0 }, {}, {}, {}, {}
  while true do
    local best, bd
    for z, d in pairs(dist) do
      if not done[z] and (not bd or d < bd) then best, bd = z, d end
    end
    if not best then break end
    done[best] = true
    for _, e in ipairs(OFA.ZoneEdges) do
      local u, v, w, m = e[1], e[2], e[3], e[4] or "walk"
      if u == best and (not dist[v] or bd + w < dist[v]) then dist[v], prev[v], pmode[v], pw[v] = bd + w, u, m, w end
      if v == best and (not dist[u] or bd + w < dist[u]) then dist[u], prev[u], pmode[u], pw[u] = bd + w, v, m, w end
    end
  end
  if not dist[b] then return nil end
  local zones, modes, legs, z = {}, {}, {}, b
  while z do
    table.insert(zones, 1, z)
    if prev[z] then table.insert(modes, 1, pmode[z]); table.insert(legs, 1, pw[z]) end
    z = prev[z]
  end
  return { zones = zones, modes = modes, legs = legs, seconds = math.min(dist[b], 1500) }
end

-- mount from level 40 (+60%); jumps between zones are capped by flight paths (~25 min)
local MOUNT_LEVEL, MOUNT_MUL, FLIGHT_CAP = 40, 1.6, 1500
local speedMul, curLevel = 1, 1
function R.SetLevel(lvl) speedMul = (lvl >= MOUNT_LEVEL) and MOUNT_MUL or 1; curLevel = lvl or 1 end

-- class teleports (no cooldown, a rune or nothing as reagent):
--   druids from level 10: "Teleport: Moonglade", then the Nighthaven flight master to their capital;
--   mages: "Teleport: <capital>" of their faction, Stormwind / Ironforge / Orgrimmar / Undercity from level 20,
--   Darnassus / Thunder Bluff from level 30. Then from the capital as usual (its flight master is known).
local MOONGLADE, druidHome = 493, nil
local TP_CAST = 20                     -- seconds: cast (10 s) + loading screen
local MOONGLADE_OUT = 600              -- seconds: Nighthaven -> the druid's capital (flight), when not measured
local TP_MARGIN = 1.15                 -- a class teleport is taken only when clearly shorter than going there
local ESCORT_SPEED, ESCORT_EXTRA, ESCORT_YD = 2.5, 120, 1200   -- escorts: NPC pace (yd/s), ambushes, unknown length
local MAGE_TP = {
  A = { { 1519, 20, "Stormwind", 3561 }, { 1537, 20, "Ironforge", 3562 }, { 1657, 30, "Darnassus", 3565 } },
  H = { { 1637, 20, "Orgrimmar", 3567 }, { 1497, 20, "Undercity", 3563 }, { 1638, 30, "Thunder Bluff", 3566 } },
}
local mageTP = nil
-- flight points: you can only FLY to zones you have already been to (their flight master is known). Toward a new
-- zone you go by road / boat, or fly to the known zone nearest to it and go on from there.
-- known = nil means "all known" (old behaviour, used when the caller does not track it).
local known, knownMemo = nil, {}
local travFaction                      -- the faction of the traveller (its flight masters)
function R.SetTraveller(ctx, knownZones)
  druidHome, mageTP = nil, nil
  if travFaction ~= ctx.faction then travFaction = ctx.faction; known, knownMemo = nil, {} end
  if ctx.classBit == 2 ^ 10 then druidHome = (ctx.faction == "H") and 1638 or 1657 end
  if ctx.classBit == 2 ^ 7 then mageTP = MAGE_TP[ctx.faction or "A"] end
  if knownZones ~= known then known, knownMemo = knownZones, {} end
end
-- the planner's state between two slices of a route build (another plan may run meanwhile: the box, a recompute)
function R.State()
  return { speedMul, curLevel, druidHome, mageTP, known, knownMemo, R.logMax, R.logStart }
end
function R.SetState(s)
  speedMul, curLevel, druidHome, mageTP, known, knownMemo, R.logMax, R.logStart = s[1], s[2], s[3], s[4], s[5], s[6], s[7], s[8]
end

function R.Learn(z)                    -- a zone you just reached: its flight point is now known
  if known and z and not known[z] then known[z] = true; knownMemo = {} end
end

-- a flight between two zones of the same continent: from flight master to flight master. Timed on real flights
-- (90 of them, 60 s to 14 min): the gryphon flies at ~30.6 yd/s along a path ~1.35 times the straight line; plus
-- ~2 min to reach the flight master and to leave the one you land at. Positions: the flight masters of your
-- faction (Data/Services.lua) placed on the continent by the game's map rectangles (Data/MapRects.lua).
local FLY_SPEED, FLY_PATH, FLY_OVERHEAD = 30.6, 1.35, 240
local fmPos, fmFaction = nil, nil
local function flightMasters(faction)
  if fmPos and fmFaction == faction then return fmPos end
  fmPos, fmFaction = {}, faction
  local rects, yards = OFA.MapRects or {}, OFA.ContinentYards or {}
  for _, f in ipairs((OFA.Services and OFA.Services.flight) or {}) do
    local z, x, y, fac = f[1], f[2], f[3], f[5]
    local r = rects[z]
    if r and not fmPos[z] and (fac == "AH" or fac == faction or not faction) then
      local cy = yards[r[1]]
      if cy then
        fmPos[z] = { r[1], (r[2] + (r[4] - r[2]) * x / 100) * cy[1], (r[3] + (r[5] - r[3]) * y / 100) * cy[2] }
      end
    end
  end
  return fmPos
end
local function flightTime(az, bz)
  local fm = flightMasters(travFaction)
  local a, b = fm[az], fm[bz]
  if not (a and b) or a[1] ~= b[1] then return nil end
  local dx, dy = a[2] - b[2], a[3] - b[3]
  return FLY_OVERHEAD + math.sqrt(dx * dx + dy * dy) * FLY_PATH / FLY_SPEED
end
R.FlightTime = flightTime
-- by road (boats included), or flying when both ends have a flight master on the same continent
local function jumpKnown(az, bz)
  local v = math.min(zoneTravel(az, bz), FLIGHT_CAP)
  local f = flightTime(az, bz)
  if f and f < v then v = f end
  return v
end

local function zoneJump(az, bz)
  if not known or known[bz] then return jumpKnown(az, bz) end
  local key = az * 100000 + bz
  local v = knownMemo[key]
  if v then return v end
  v = zoneTravel(az, bz)
  for k in pairs(known) do
    if k ~= bz then
      local via = jumpKnown(az, k) + zoneTravel(k, bz)
      if via < v then v = via end
    end
  end
  knownMemo[key] = v
  return v
end
R.zoneJump = zoneJump

-- Death skip (up to level 10, no resurrection sickness yet): die and come back at the spirit healer nearest to
-- where you died, then walk on from there. Worth it when that graveyard is much closer to where you are going.
R.DEATH_MAX_LEVEL, R.DEATH_SEC = 10, 40
function R.NearestGraveyard(p)
  local best, bd
  for _, g in ipairs((OFA.Graveyards and OFA.Graveyards[p.z]) or {}) do
    local d = U.dist(p.x, p.y, g[1], g[2])
    if not bd or d < bd then best, bd = g, d end
  end
  return best
end
local function deathSkip(a, b)          -- seconds, graveyard (same zone only)
  if curLevel > R.DEATH_MAX_LEVEL or a.z ~= b.z then return nil end
  local g = R.NearestGraveyard(a)
  if not g then return nil end
  return R.DEATH_SEC + U.dist(g[1], g[2], b.x, b.y) * ydPerUnit(a.z) / (SPEED * speedMul), g
end
R.deathSkip = deathSkip

local function travel(a, b)
  if not a or not b then return 0 end
  if a.z == b.z then
    local t = U.dist(a.x, a.y, b.x, b.y) * ydPerUnit(a.z) / (SPEED * speedMul)
    if curLevel <= R.DEATH_MAX_LEVEL and t > R.DEATH_SEC then
      local d = deathSkip(a, b)
      if d and d < t then t = d end
    end
    return t
  end
  local t = zoneJump(a.z, b.z) / speedMul
  local tp = R.Teleport(a.z, b.z)
  if tp and tp * TP_MARGIN < t then t = tp end
  return t
end
R.travel = travel

-- the death skip for a character (the box): seconds and the graveyard, if it beats walking from a to b
function R.DeathSkipFor(level, a, b)
  if not (a and b) or level > R.DEATH_MAX_LEVEL or a.z ~= b.z then return nil end
  local sl, ss = curLevel, speedMul
  R.SetLevel(level)
  local walk = U.dist(a.x, a.y, b.x, b.y) * ydPerUnit(a.z) / (SPEED * speedMul)
  local t, g = deathSkip(a, b)
  curLevel, speedMul = sl, ss
  if t and t < walk - 20 then return t, g, walk end
  return nil
end

-- the same for a character (the box): does not change the planner's state
function R.TeleportFor(ctx, az, bz)
  local sd, sm, sl, ss = druidHome, mageTP, curLevel, speedMul
  druidHome = (ctx.classBit == 2 ^ 10) and ((ctx.faction == "H") and 1638 or 1657) or nil
  mageTP = (ctx.classBit == 2 ^ 7) and MAGE_TP[ctx.faction or "A"] or nil
  R.SetLevel(ctx.level or 1)
  local t, which = R.Teleport(az, bz)
  druidHome, mageTP, curLevel, speedMul = sd, sm, sl, ss
  -- the spell's name (in the client's language when the game knows it)
  local name
  local spell = OFA.Names and OFA.Names.Spell or function(_, en) return en end
  if which == "moonglade" then name = spell(18960, "Teleport: Moonglade")
  elseif type(which) == "table" then name = spell(which[4], "Teleport: " .. which[3]) end
  return t, name
end

-- the best class teleport from zone az to zone bz at the current level: seconds and which teleport ("moonglade" or
-- the capital's entry; nil if none helps or you are already in Moonglade). In the planner's hot path: no strings.
function R.Teleport(az, bz)
  local best, name
  if druidHome and curLevel >= 10 and az ~= bz then
    local t
    if bz == MOONGLADE then t = TP_CAST
    else
      local from = (az == MOONGLADE) and 0 or TP_CAST
      local out = R.FlightTime and R.FlightTime(MOONGLADE, druidHome) or MOONGLADE_OUT
      t = from + out + (bz == druidHome and 0 or zoneJump(druidHome, bz) / speedMul)
    end
    best, name = t, "moonglade"
    if az == MOONGLADE then name = nil end      -- already there: just the flight home
  end
  if mageTP and az ~= bz then
    for _, c in ipairs(mageTP) do
      if curLevel >= c[2] and az ~= c[1] then
        local t = TP_CAST + (bz == c[1] and 0 or zoneJump(c[1], bz) / speedMul)
        if not best or t < best then best, name = t, c end
      end
    end
  end
  return best, name
end
R.zoneTravel = zoneTravel

local function pdist(a, b)            -- distance in yards (1e9 if different zones)
  if a.z ~= b.z then return 1e9 end
  return U.dist(a.x, a.y, b.x, b.y) * ydPerUnit(a.z)
end

---------------------------------------------------------------- data preparation
local prepared = false
R.NOT_LEVELING = { [60860] = true, [60870] = true }   -- "Your Reward has Arrived!", "A Special Gift"

-- the data changed (community corrections, Core/Community.lua): prepare again at the next use
function R.Reprepare() prepared = false end

function R.Prepare()
  if prepared then return end
  prepared = true
  OFA.DungeonById = {}
  for _, d in ipairs(OFA.Dungeons or {}) do OFA.DungeonById[d.id] = d end
  OFA.uiToZone = {}
  for z, info in pairs(OFA.Zones) do
    if info.ui then OFA.uiToZone[info.ui] = z end
  end
  OFA.Followups = {}
  R.all = {}
  R.repFactions, R.matItems = {}, {}
  local function addFollow(pre, id)
    local t = OFA.Followups[pre]
    if not t then t = {}; OFA.Followups[pre] = t end
    t[#t + 1] = id
  end
  -- Forever reward quests (gifts, login rewards): not leveling quests
  for id in pairs(R.NOT_LEVELING) do OFA.Data.quests[id] = nil end
  for id, q in pairs(OFA.Data.quests) do
    q.id = id
    -- a quest started by an item (Croaky's Head...): picked up where the item comes from (Data/ItemStarts.lua)
    local drop = q.s and not q.s.x and q.s.item and OFA.ItemStarts and OFA.ItemStarts[id]
    if drop then
      q.s = { n = drop.n, z = drop.z, x = drop.x, y = drop.y, item = q.s.item, drop = drop.item, dk = drop.k }
      if drop.elite then q.elite = true end         -- the item comes from an elite: a group, like elite quests
    end
    -- elites to beat (Data/Elite.lua: an elite objective, or spots guarded by elites like the Plaguewood buildings)
    q.eliteLvl = (OFA.Data.eliteLvl and OFA.Data.eliteLvl[id]) or (q.elite and q.lvl) or nil
    -- objectives with an internal placeholder name ("<TXT>... Quest Doodad"): world PvP and event quests (tower
    -- captures in Eastern Plaguelands, Silithus dust), not something a leveling route can plan
    for _, o in ipairs(q.o or {}) do
      if type(o.name) == "string" and (o.name:find("Doodad", 1, true) or o.name:find("<TXT>", 1, true)) then q.event = true end
    end
    q.P = (q.s and q.s.x) and q.s or nil
    q.F = (q.f and q.f.x) and q.f or nil
    -- a class quest: for one or two classes (the trainer's tasks). A quest open to almost every class but one
    -- ("Vile Familiars": warlocks have their own) is an ordinary quest of its zone, with the zone rules
    if q.classes then
      local n, m = 0, q.classes % 2048
      while m > 0 do n = n + m % 2; m = math.floor(m / 2) end
      q.classQ = n <= 2 or nil
    end
    -- level missing in the database (0): never "your level"; use the minimum level and the zone's level range
    if not q.lvl or q.lvl < 1 then
      local where = q.P or q.F
      local Z = where and OFA.Zones[where.z]
      local zmin = (Z and not Z.hub) and Z.min or 1
      q.lvl = math.max(q.min or 1, zmin)
      q.lvlGuess = true
    end
    -- objectives with an item that has no place on the map: vendor (buy it there) or materials (need it in bags)
    local srcs = OFA.Data.itemSrc
    if srcs and not q.inst then
      for _, o in ipairs(q.o or {}) do
        local src = o.t == "item" and not o.p and not o.c and o.id and srcs[o.id]
        if src and src.v then
          local want = q.oz or (q.P and q.P.z) or src.v[1][1]
          local pts = {}
          for _, v in ipairs(src.v) do if v[1] == want then pts[#pts + 1] = { v[2], v[3] } end end
          if #pts == 0 then want = src.v[1][1]; for _, v in ipairs(src.v) do if v[1] == want then pts[#pts + 1] = { v[2], v[3] } end end end
          if not q.oz or q.oz == want then
            q.oz = want
            o.p, o.c, o.buy = pts, pts[1], true
            for _, v in ipairs(src.v) do if v[1] == want then o.vendor = v[4]; break end end
          end
        elseif src and src.m then
          q.mats = q.mats or {}
          q.mats[#q.mats + 1] = o.id
          R.matItems[o.id] = true
        end
      end
    end
    if q.minRep then R.repFactions[q.minRep[1]] = true end
    if q.maxRep then R.repFactions[q.maxRep[1]] = true end
    if q.inst then
      local d = OFA.DungeonById[q.inst]
      q.O = d and d.entrance or nil
    else
      local sx, sy, n = 0, 0, 0
      for _, o in ipairs(q.o or {}) do
        if o.c then sx = sx + o.c[1]; sy = sy + o.c[2]; n = n + 1 end
      end
      if n > 0 and q.oz then q.O = { z = q.oz, x = sx / n, y = sy / n } end
    end
    -- objective centers (one per distinct area) to estimate the loop better
    q.Os = {}
    if not q.inst and q.oz then
      for _, o in ipairs(q.o or {}) do
        if o.c then
          local dup = false
          for _, e in ipairs(q.Os) do
            if U.dist(e.x, e.y, o.c[1], o.c[2]) * ydPerUnit(q.oz) < 250 then dup = true; break end
          end
          if not dup then q.Os[#q.Os + 1] = { z = q.oz, x = o.c[1], y = o.c[2] } end
        end
      end
    end
    q.work = S.workSeconds(q)
    -- an escort: you walk at the pace of the NPC (slow, with ambushes) from where it starts to where it goes,
    -- e.g. Tooga in Tanaris, 2300 yards. Counted as such, it is taken only when it is worth that time.
    local txt = q.txt and q.txt:lower() or ""
    if txt:find("escort", 1, true) or txt:find("the way back", 1, true) or txt:find("safely through", 1, true) then
      q.escort = true
      local far = 0
      local from = q.P
      for _, o in ipairs(q.o or {}) do
        if from and o.c and from.z == (q.oz or from.z) then
          far = math.max(far, pdist(from, { z = from.z, x = o.c[1], y = o.c[2] }))
        end
      end
      if from and q.F and q.F.z == from.z then far = math.max(far, pdist(from, q.F)) end
      if far <= 0 or far >= 1e8 then far = ESCORT_YD end
      q.work = q.work + ESCORT_EXTRA + far / ESCORT_SPEED
    end
    for _, p in ipairs(q.pre or {}) do addFollow(p, id) end
    for _, p in ipairs(q.preAll or {}) do addFollow(p, id) end
    R.all[#R.all + 1] = q
  end
  table.sort(R.all, function(a, b) return a.id < b.id end)
  -- class quests of the same class and level from another quest giver (the same training, another city)
  local byClass = {}
  for _, q in ipairs(R.all) do
    if q.classQ and not q.pre and not q.preAll and q.s and q.lvl then
      local k = q.classes .. ":" .. q.lvl
      byClass[k] = byClass[k] or {}
      byClass[k][#byClass[k] + 1] = q
    end
  end
  for _, q in ipairs(R.all) do
    q.classAlt = nil
    if q.classQ and not q.pre and not q.preAll and q.s and q.lvl then
      for d = -1, 1 do
        for _, a in ipairs(byClass[q.classes .. ":" .. (q.lvl + d)] or {}) do
          if a ~= q and a.s.n ~= q.s.n and (a.races or 0) == (q.races or 0) and a.fac == q.fac then
            q.classAlt = q.classAlt or {}
            q.classAlt[#q.classAlt + 1] = a
          end
        end
      end
    end
  end
end

---------------------------------------------------------------- eligibility
-- sim = { lvl, completed, active }; opts = { ignoreZone, ignoreDungeon, maxOver }
-- Blizzard green range (how many levels below you a quest stays green; below that it is grey)
function R.GreenRange(lvl)
  if lvl <= 5 then return 5 end
  if lvl <= 39 then return 5 + math.floor(lvl / 10) end
  if lvl <= 59 then return 1 + math.floor(lvl / 5) end
  return 9
end


-- reputation value (Blizzard bar value: 0 neutral, 3000 friendly, 9000 honored...) with a faction:
-- the simulated one along the route if any, else the one read from the game, else neutral
function R.RepOf(ctx, sim, f)
  local v = sim and sim.rep and sim.rep[f]
  if v == nil then v = ctx.rep and ctx.rep[f] end
  return v or 0
end

local function gainRep(sim, q)
  if not q.rep then return end
  sim.rep = sim.rep or {}
  for _, r in ipairs(q.rep) do
    if R.repFactions[r[1]] then sim.rep[r[1]] = (sim.rep[r[1]] or 0) + r[2] end
  end
end
R.GainRep = gainRep

function R.eligible(q, ctx, sim, opts)
  opts = opts or {}
  local profile = ctx.profile
  local lvl = sim.lvl
  if sim.completed[q.id] or sim.active[q.id] or ctx.ignored[q.id] then return false end
  if not q.P then return false end
  if q.s and q.s.item and not q.s.drop then return false end    -- started by an item: only with a known source
  if q.event then return false end                               -- world PvP / event quest (Prepare)
  if q.communityMissing then return false end                    -- not offered, say the players (Community)
  if (q.min or 1) > lvl then return false end
  if q.maxl and lvl > q.maxl then return false end
  local ql = q.lvl
  if not ql or ql < 1 then ql = lvl end
  if ql > lvl + (opts.maxOver or profile.maxOver) + (sim.relax or 0) then return false end
  -- Grey quests are NOT excluded: the score already counts their reduced XP (10-40%) and the planner takes them only
  -- when they are almost free (on the way) or open a chain. Measured: excluding them makes the route 7-11% slower.
  if q.fac and ctx.faction and q.fac ~= ctx.faction then return false end
  -- reputation: from the game, plus what the route earns on the way (sim.rep)
  if q.minRep or q.maxRep then
    local f = (q.minRep or q.maxRep)[1]
    if q.minRep and R.RepOf(ctx, sim, q.minRep[1]) < q.minRep[2] then return false end
    if q.maxRep and R.RepOf(ctx, sim, q.maxRep[1]) >= q.maxRep[2] then return false end
  end
  -- materials (crafted / auction house / fishing): only if you already have them
  if q.mats then
    for _, id in ipairs(q.mats) do
      if not (ctx.items and (ctx.items[id] or 0) > 0) then return false end
    end
  end
  if q.classes and not U.hasBit(q.classes, ctx.classBit) then return false end
  if q.races and not U.hasBit(q.races, ctx.raceBit) then return false end
  -- elites: with "group elite quests" on, always; otherwise only once you outlevel them enough to do it alone
  if q.eliteLvl and not ctx.allowElite and not opts.ignoreElite and lvl < q.eliteLvl + R.SOLO_ELITE then return false end
  if q.parent and not sim.active[q.parent] then return false end
  if q.next and (sim.completed[q.next] or sim.active[q.next]) then return false end
  if q.excl then
    for _, e in ipairs(q.excl) do
      if sim.completed[e] or sim.active[e] then return false end
    end
  end
  if q.preAll then
    for _, p in ipairs(q.preAll) do
      if not sim.completed[p] then return false end
    end
  end
  if q.pre then
    local any = false
    for _, p in ipairs(q.pre) do
      if sim.completed[p] then any = true; break end
    end
    if not any then return false end
  end
  if q.inst and OFA.Advisor and not OFA.Advisor.OpenTo(OFA.DungeonById[q.inst], ctx.faction) then return false end
  if q.inst and not opts.ignoreDungeon then
    if ctx.dungeons == false then return false end
    local d = OFA.DungeonById[q.inst]
    if d and lvl < d.rec[1] - 2 then return false end
  end
  if q.chain and not opts.ignoreDungeon then
    -- dungeon pre-chain: don't start it too early. Without dungeons its outdoor quests stay normal quests
    local d = OFA.DungeonById[q.chain]
    if d and ctx.dungeons ~= false and lvl < d.rec[1] - 8 then return false end
  end
  if not opts.ignoreZone then
    local Z = OFA.Zones[q.P.z]
    local selected = ctx.zones[q.P.z]
    local near = ctx.nearZones
    local isNear = (not near) or near[q.P.z]
    local chained = (q.pre or q.preAll) and isNear
    -- dungeons and their pre-chains: always in the route, even outside the chosen zones (lots of XP)
    local dungeonOk = q.inst or (q.chain and ctx.dungeons ~= false)
    -- class quests: essential, in zones near the chosen ones
    local classOk = q.classQ and isNear
    -- "city" quests (Stormwind, Ironforge): only class, chain, or if you are there
    local hubOk = Z and Z.hub and (q.classQ or (ctx.pos and ctx.pos.z == q.P.z))
    if not (selected or chained or dungeonOk or classOk or hubOk) then return false end
    -- objectives and turn-in in your zones too (not a trip to a zone you did not choose, e.g. Winterspring > Felwood)
    if not (dungeonOk or classOk) and not R.ZonesOk(q, ctx) then return false end
    -- a class quest outside your zones when the same class has one for that level inside them (e.g. the warriors'
    -- level 10 quests: Bartleby in Stormwind or Vejrek in Ironforge / Dun Morogh): the one on your way
    if classOk and not dungeonOk and q.classAlt and not R.ZonesOk(q, ctx) then
      for _, a in ipairs(q.classAlt) do
        if not sim.completed[a.id] and R.ZonesOk(a, ctx) and (not a.P or ctx.zones[a.P.z] or (OFA.Zones[a.P.z] and OFA.Zones[a.P.z].hub)) then
          return false
        end
      end
    end
  end
  return true
end

-- the quest's objectives and turn-in are in your zones (or a capital); state "ready" checks only the turn-in
local function zoneIn(z, ctx)
  local Z = OFA.Zones[z]
  return ctx.zones[z] or (Z and Z.hub) or false
end
function R.ZonesOk(q, ctx, ready)
  if not ready and q.oz and not q.inst and not zoneIn(q.oz, ctx) then return false end
  if q.F and not zoneIn(q.F.z, ctx) then return false end
  return true
end

-- a quest already in your log: followed by the route only if it fits your choices (zones, elites); otherwise it
-- is shown as "not on your route" (a class or dungeon quest always fits)
function R.ActiveOk(q, ctx, lvl, ready)
  if q.event then return false end
  if q.inst or (q.chain and ctx.dungeons ~= false) or q.classQ then return true end
  if not ready and q.eliteLvl and not ctx.allowElite and lvl < q.eliteLvl + R.SOLO_ELITE then return false end
  return R.ZonesOk(q, ctx, ready)
end

-- breadcrumb: a quest with nothing to do but walk to an NPC far away (e.g. "Rest and Relaxation", Northshire -> Goldshire)
local BREAD_YD, AREA_YD = 400, 600
local function isBreadcrumb(q)
  if q.work > 0 or q.inst or not (q.P and q.F) then return false end
  return q.P.z ~= q.F.z or pdist(q.P, q.F) > BREAD_YD
end

-- extra: quests one level above the usual limit. They never start a group (a trip is not made for them), but
-- they join a group in their own area: so the quests of one place are done in one visit, not two.
local function collect(ctx, sim)
  local out = {}
  local yield, k = U.Yield, 0
  local overExtra = sim.relax == 0 and { maxOver = ctx.profile.maxOver + 1 } or nil
  for _, q in ipairs(R.all) do
    k = k + 1
    if k % 400 == 0 then yield() end
    if not (ctx.ignored[q.id] or sim.dropped[q.id]) then
      local a = sim.active[q.id]
      if a then
        if R.ActiveOk(q, ctx, sim.lvl, a.complete) then
          out[#out + 1] = { q = q, state = a.complete and "ready" or "active" }
        end
      elseif R.eligible(q, ctx, sim) then
        out[#out + 1] = { q = q, state = "avail" }
      elseif overExtra and R.eligible(q, ctx, sim, overExtra) then
        out[#out + 1] = { q = q, state = "avail", extra = true }
      end
    end
  end
  return out
end

---------------------------------------------------------------- bundle evaluation
local function orderNN(pos, list)
  local rem, out, t, cur = {}, {}, 0, pos
  for i, it in ipairs(list) do rem[i] = it end
  while #rem > 0 do
    local bi, bt
    for i, it in ipairs(rem) do
      local tt = cur and travel(cur, it.pt) or 0
      if not bt or tt < bt then bi, bt = i, tt end
    end
    local it = table.remove(rem, bi)
    t = t + bt
    cur = it.pt
    out[#out + 1] = it
  end
  return out, t, cur
end



-- One route through pick-ups, objectives and turn-ins of a bundle, with only the logical order per quest:
-- pick up -> objectives -> turn in. (A breadcrumb is picked up when you pass its NPC, not first.)
local function seqTime(pos, seq)
  local t, cur = 0, pos
  for _, n in ipairs(seq) do
    if cur then t = t + travel(cur, n.pt) end
    cur = n.pt
  end
  return t, cur
end

-- rank of a node inside its quest: 1 pick, 2 work, 3 turn.
-- A sequence is valid if, for every quest, the pick-up comes first and the turn-in comes after all its objectives.
local function isValid(seq)
  local stage, works, need = {}, {}, {}
  for _, n in ipairs(seq) do
    if n.r == 2 then need[n.c] = (need[n.c] or 0) + 1 end
  end
  for _, n in ipairs(seq) do
    local c = n.c
    local st = stage[c] or 0
    if n.r == 1 then
      if st > 0 then return false end
    elseif n.r == 2 then
      if st == 3 then return false end
      works[c] = (works[c] or 0) + 1
    else
      if (works[c] or 0) < (need[c] or 0) then return false end
    end
    if n.r > st then stage[c] = n.r end
    if n.r ~= 1 and st == 0 and c.state == "avail" then return false end   -- objective/turn-in before its pick-up
  end
  return true
end

-- greedy nearest neighbour among the nodes whose quest is ready for them
local function orderPrec(pos, nodes)
  local pickLeft, worksLeft = {}, {}
  for _, n in ipairs(nodes) do
    if n.r == 1 then pickLeft[n.c] = 1 elseif n.r == 2 then worksLeft[n.c] = (worksLeft[n.c] or 0) + 1 end
  end
  local rem, out, cur = {}, {}, pos
  for i, n in ipairs(nodes) do rem[i] = n end
  while #rem > 0 do
    local bi, bt
    for i, n in ipairs(rem) do
      local c = n.c
      local ok = n.r == 1 or ((pickLeft[c] or 0) == 0 and (n.r == 2 or (worksLeft[c] or 0) == 0))
      if ok then
        local tt = cur and travel(cur, n.pt) or 0
        if not bt or tt < bt then bi, bt = i, tt end
      end
    end
    if not bi then bi = 1 end                    -- safety: should not happen
    local n = table.remove(rem, bi)
    if n.r == 1 then pickLeft[n.c] = 0 elseif n.r == 2 then worksLeft[n.c] = worksLeft[n.c] - 1 end
    out[#out + 1] = n
    cur = n.pt
  end
  return out
end

-- improvement with a distance matrix: move single nodes (or-opt) and reverse segments (2-opt); a move is kept
-- only if it shortens the route and keeps the order valid
local function improvePrec(pos, seq)
  local n = #seq
  local D = {}                                   -- D[i][j], index 0 = start position
  local pts = { [0] = pos }
  for i = 1, n do pts[i] = seq[i].pt end
  for i = 0, n do
    local row = {}
    for j = 1, n do row[j] = (pts[i] and i ~= j) and travel(pts[i], pts[j]) or 0 end
    D[i] = row
  end
  local idx = {}                                 -- current order as node indices
  for i = 1, n do idx[i] = i end
  local function d(a, b) if not b then return 0 end return D[a or 0][b] end
  local function asSeq(ix) local o = {} for k = 1, n do o[k] = seq[ix[k]] end return o end
  local improved, passes = true, 0
  while improved and passes < 4 do
    improved, passes = false, passes + 1
    -- or-opt: take the node at position i and insert it before position j
    for i = 1, n do
      local a, x, b = idx[i - 1], idx[i], idx[i + 1]
      local gainRemove = d(a, x) + d(x, b) - d(a, b)
      if gainRemove > 0.5 then
        for j = 1, n + 1 do
          if j ~= i and j ~= i + 1 then
            local p, q = idx[j - 1], idx[j]
            if j - 1 == i then p = a end
            local addCost = d(p, x) + d(x, q) - d(p, q)
            if addCost < gainRemove - 0.5 then
              local cand = {}
              for k = 1, n do if k ~= i then cand[#cand + 1] = idx[k] end end
              table.insert(cand, (j > i) and (j - 1) or j, x)
              if isValid(asSeq(cand)) then idx, improved = cand, true; break end
            end
          end
        end
      end
    end
    -- 2-opt: reverse the segment i..j (symmetric travel assumed for the estimate, checked by validity)
    for i = 1, n - 1 do
      for j = i + 1, n do
        local a, b, c, e = idx[i - 1], idx[i], idx[j], idx[j + 1]
        local delta = d(a, c) + d(b, e) - d(a, b) - d(c, e)
        if delta < -0.5 then
          local cand = {}
          for k = 1, i - 1 do cand[#cand + 1] = idx[k] end
          for k = j, i, -1 do cand[#cand + 1] = idx[k] end
          for k = j + 1, n do cand[#cand + 1] = idx[k] end
          if isValid(asSeq(cand)) then idx, improved = cand, true end
        end
      end
    end
  end
  return asSeq(idx)
end

-- refine = true: improved order (for the chosen bundle); false: nearest neighbour only (fast)
local function evaluate(batch, pos, ctx, lvl, refine, home)
  local nodes = {}
  local instDone, workT, xp, gain, deferred = {}, 0, 0, 0, {}
  local nPick, nTurn = 0, 0
  for _, c in ipairs(batch) do
    local q = c.q
    local qx = S.xp(q, lvl, ctx)
    -- turn-in in another zone: deferred until you pass by (counts only partly in this bundle's score)
    local defer = home and q.F and q.F.z ~= home
    if defer then
      deferred[q.id] = true
      xp = xp + qx * R.DEFER_CREDIT
    else
      xp = xp + qx
      gain = gain + qx
    end
    c.nWork = 0
    if c.state == "avail" then nodes[#nodes + 1] = { pt = q.P, c = c, r = 1 }; nPick = nPick + 1 end
    if c.state ~= "ready" and (q.work > 0 or q.inst) then
      if q.inst then
        nodes[#nodes + 1] = { pt = q.O or q.P or q.F, c = c, r = 2 }
        c.nWork = 1
        if not instDone[q.inst] then
          instDone[q.inst] = true
          workT = workT + S.dungeonSeconds(q.inst)
        end
      else
        local pts = (q.Os and #q.Os > 0) and q.Os or { q.O or q.P or q.F }
        for _, pt in ipairs(pts) do nodes[#nodes + 1] = { pt = pt, c = c, r = 2 }; c.nWork = c.nWork + 1 end
        workT = workT + q.work
      end
    end
    if q.F and not deferred[q.id] then nodes[#nodes + 1] = { pt = q.F, c = c, r = 3 }; nTurn = nTurn + 1 end
  end
  local seq, tt, endp
  if refine then
    -- the chosen group: one route with the logical order per quest, then improved
    seq = orderPrec(pos, nodes)
    if #seq >= 3 then seq = improvePrec(pos, seq) end
    tt, endp = seqTime(pos, seq)
  else
    -- quick estimate to compare candidate groups: pick-ups, objectives, turn-ins (nearest neighbour each)
    local P1, P2, P3 = {}, {}, {}
    for _, nd in ipairs(nodes) do
      if nd.r == 1 then P1[#P1 + 1] = nd elseif nd.r == 2 then P2[#P2 + 1] = nd else P3[#P3 + 1] = nd end
    end
    local o1, t1, p1 = orderNN(pos, P1)
    local o2, t2, p2 = orderNN(p1 or pos, P2)
    local o3, t3, p3 = orderNN(p2 or p1 or pos, P3)
    seq = {}
    for _, o in ipairs({ o1, o2, o3 }) do for _, nd in ipairs(o) do seq[#seq + 1] = nd end end
    tt, endp = t1 + t2 + t3, p3 or p2 or p1 or pos
  end
  local picks, works, turns = {}, {}, {}
  for _, n in ipairs(seq) do
    local item = { pt = n.pt, c = n.c }
    if n.r == 1 then picks[#picks + 1] = item elseif n.r == 2 then works[#works + 1] = item else turns[#turns + 1] = item end
  end
  local fixed = PICKUP_SEC * nPick + TURNIN_SEC * nTurn
  -- quest log slots along the route (pick-up +1, turn-in -1): must never go over the limit
  local cnt, peak = R.logStart or 0, R.logStart or 0
  for _, nd in ipairs(seq) do
    if nd.r == 1 then cnt = cnt + 1 elseif nd.r == 3 then cnt = cnt - 1 end
    if cnt > peak then peak = cnt end
  end
  return { time = tt + workT + fixed, peak = peak, logEnd = cnt, xp = xp, gain = gain, deferred = deferred, seq = seq,
    picks = picks, works = works, turns = turns, endpos = endp or pos,
    travel = tt, work = workT, fixed = fixed }
end

local function refsOf(c)
  local q, r = c.q, {}
  if c.state == "avail" and q.P then r[#r + 1] = q.P end
  if c.state ~= "ready" and q.O then r[#r + 1] = q.O end
  if q.F then r[#r + 1] = q.F end
  return r
end

R.dist = pdist

local function minDist(a, b)
  local m = 1e9
  for _, p in ipairs(a.refs) do
    for _, r in ipairs(b.refs) do
      local d = pdist(p, r)
      if d < m then m = d end
    end
  end
  return m
end

-- "home" zone of a candidate: where it is picked up, where the objectives are, or where it is turned in
local function homeOf(c)
  local q = c.q
  if c.state == "avail" then return q.P and q.P.z end
  if c.state == "ready" then return q.F and q.F.z end
  return (q.O and q.O.z) or (q.P and q.P.z)
end
R.homeOf = homeOf

-- the most quests a bundle may have in the log at once: the game limit, or what you already have if the log is
-- already over it (a full log must not block the bundles that only finish quests)
function R.LogCap() return math.max(R.logMax or 20, R.logStart or 0) end

local function joinable(seed, c, home)
  if home and homeOf(c) ~= home then return false end
  if c.q.inst or seed.q.inst then return false end        -- dungeons are done with their own dedicated bundle
  local sq, cq = seed.q, c.q
  -- a breadcrumb joins only the group around its turn-in: picked up on the way there, never as a detour
  if c.state == "avail" and isBreadcrumb(cq) and not OFA.Followups[cq.id] then
    for _, b in ipairs(seed.refs) do
      if b.z == cq.F.z and pdist(b, cq.F) <= AREA_YD then return true end
    end
    return false
  end
  if minDist(seed, c) <= R_PICK then return true end
  if cq.O and sq.O and pdist(cq.O, sq.O) <= R_OBJ then
    if c.state ~= "avail" then return true end
    for _, b in ipairs(seed.refs) do
      if pdist(cq.P, b) <= R_EN_ROUTE then return true end
    end
  end
  return false
end

-- class quests up to level 30 teach abilities (forms, totems, pets, stances, taming): worth more than their XP
local TRAIN_LVL = 30
local function weightOf(c, profile)
  local q, w = c.q, 1
  if c.state ~= "avail" then w = w * profile.activeBonus end
  if OFA.Followups[q.id] then w = w * (1 + profile.chainBonus) end
  if q.inst or q.chain then w = w * profile.dungeonWeight end
  if q.classQ then w = w * ((q.lvl or 0) <= TRAIN_LVL and profile.trainBonus or profile.classBonus) end
  return w
end

local function buildBundle(seed, cands, pos, ctx, lvl, keepFrac)
  local home = homeOf(seed)
  local batch = { seed }
  local cur = evaluate(batch, pos, ctx, lvl, false, home)
  local pool = {}
  for _, c in ipairs(cands) do
    if c ~= seed and joinable(seed, c, home) then
      pool[#pool + 1] = { c = c, d = minDist(seed, c) }
    end
  end
  table.sort(pool, function(a, b)
    if a.d ~= b.d then return a.d < b.d end
    return a.c.q.id < b.c.q.id
  end)
  for _, it in ipairs(pool) do
    U.Yield()
    if #batch >= MAX_BUNDLE then break end
    batch[#batch + 1] = it.c
    local nxt = evaluate(batch, pos, ctx, lvl, false, home)
    if nxt.peak > R.LogCap() then
      batch[#batch] = nil                          -- would overflow the quest log
      nxt = nil
    end
    if nxt then
    local dt, dxp = nxt.time - cur.time, nxt.xp - cur.xp
    local base = cur.xp / math.max(cur.time, 10)
    if it.c.state ~= "avail" or dt <= 20 or (dxp / math.max(dt, 1)) >= keepFrac * base then
      cur = nxt
    else
      batch[#batch] = nil
    end
    end
  end
  return batch, cur, home
end

-- Dungeon bundle: all available/active quests of a dungeon, the dungeon and the turn-ins in a single trip
local function dungeonBundles(cands, pos, ctx, lvl, profile)
  local by = {}
  for _, c in ipairs(cands) do
    local id = c.q.inst
    if id and not ctx.ignoredDungeons[id] then
      by[id] = by[id] or {}
      table.insert(by[id], c)
    end
  end
  local out = {}
  for id, list in pairs(by) do
    U.Yield()
    local d = OFA.DungeonById[id]
    local ok = d and lvl >= d.rec[1] - 1 and (#list >= (profile.dungeonMinQuests or 2) or list[1].state ~= "avail")
    if ok then
      local e = evaluate(list, pos, ctx, lvl, false, nil)
      out[#out + 1] = { batch = list, e = e, score = (e.xp / math.max(e.time, 10)) * profile.dungeonWeight }
    end
  end
  return out
end

---------------------------------------------------------------- level simulation
local function gainXP(sim, amount)
  sim.xp = sim.xp + amount
  while true do
    local need = sim.xpMax or OFA.XP.toNext[sim.lvl]
    if not need or sim.xp < need then break end
    sim.xp = sim.xp - need
    sim.lvl = sim.lvl + 1
    sim.xpMax = nil
  end
end

local function objectiveSummary(q)
  local names = {}
  for _, o in ipairs(q.o or {}) do
    if o.name and #names < 2 then names[#names + 1] = o.name end
  end
  return table.concat(names, ", ")
end

-- Emits the steps of a chosen bundle in route order. Each step gets t (seconds from the plan start, when the step is
-- done) and each turn-in its xp; turn-ins also go to `events` (time to the next level). Same time model as evaluate:
-- travel + objective work + pick-up/turn-in, so the last step is at about the bundle's e.time.
local function emit(steps, e, sim, bi, ctx, t0, events)
  local instSeen, seenObj = {}, {}
  local t, cur, instDone, objStep = t0 or 0, sim.pos, {}, {}
  for _, n in ipairs(e.seq) do
    local q = n.c.q
    if cur then t = t + travel(cur, n.pt) end
    cur = n.pt
    if n.r == 1 then
      t = t + PICKUP_SEC
      steps[#steps + 1] = { kind = "pickup", q = q.id, name = q.name, qlvl = q.lvl, who = q.s and q.s.n,
        turn = q.f and q.f.n, z = q.P.z, x = q.P.x, y = q.P.y, lvl = sim.lvl, b = bi, t = t }
    elseif n.r == 2 then
      if q.inst then
        if not instDone[q.inst] then instDone[q.inst] = true; t = t + S.dungeonSeconds(q.inst) end
        if not instSeen[q.inst] then
          instSeen[q.inst] = true
          local ids = {}
          for _, m in ipairs(e.seq) do
            if m.r == 2 and m.c.q.inst == q.inst then ids[#ids + 1] = m.c.q.id end
          end
          local d = OFA.DungeonById[q.inst]
          steps[#steps + 1] = { kind = "dungeon", inst = q.inst, name = d and d.name or q.inst, quests = ids,
            z = q.O.z, x = q.O.x, y = q.O.y, lvl = sim.lvl, b = bi, t = t }
        end
      else
        t = t + q.work / math.max(n.c.nWork or 1, 1)
        if not seenObj[q.id] then
          seenObj[q.id] = true                     -- a single "complete" step per quest (first spot visited)
          local pt = n.pt
          steps[#steps + 1] = { kind = "objective", q = q.id, name = q.name, qlvl = q.lvl, what = objectiveSummary(q), turn = q.f and q.f.n,
            z = pt.z, x = pt.x, y = pt.y, lvl = sim.lvl, b = bi, noCoords = (q.O == nil) or nil, t = t }
          objStep[q.id] = steps[#steps]
        else
          objStep[q.id].t = t                      -- the objective is done at its last spot
        end
      end
    else
      t = t + TURNIN_SEC
      local xp = S.xp(q, sim.lvl, ctx) * (1 + R.MOB_XP_FACTOR)
      steps[#steps + 1] = { kind = "turnin", q = q.id, name = q.name, qlvl = q.lvl, who = q.f and q.f.n,
        z = q.F.z, x = q.F.x, y = q.F.y, lvl = sim.lvl, b = bi, t = t, xp = xp }
      if events then events[#events + 1] = { t = t, xp = xp } end
    end
  end
end


-- ctx: level, xp, xpMax, pos, completed, active, zones, ignored, profile, raceBit, classBit,
--      allowElite, xpOverride, stopLevel
-- "near" zones: the chosen ones + those within 15 minutes of travel (chains do not take you too far)
-- seconds along the plan until `need` XP is earned (nil if the plan does not get there)
function R.TimeToXP(plan, need)
  if not (plan and plan.events) or not need then return nil end
  if need <= 0 then return 0 end
  local got = 0
  for _, ev in ipairs(plan.events) do
    got = got + ev.xp * (1 + (R.MOB_XP_FACTOR or 0))       -- the same level model as the planner (mobs on the way)
    if got >= need then return ev.t end
  end
  return nil
end

function R.NearZones(ctx)
  local near = {}
  for z in pairs(ctx.zones) do near[z] = true end
  for z in pairs(OFA.Zones) do
    if not near[z] then
      for sel in pairs(ctx.zones) do
        if zoneTravel(sel, z) <= 900 then near[z] = true; break end
      end
    end
  end
  return near
end

-- Grinding: XP of one mob of level m for a player of level p (the game's formula, near your level), and the time a
-- kill takes with the rest (the pace learned while playing scales it like everything else).
R.GRIND_KILL_SEC = 40
R.GRIND_MAX_SEC = 900                  -- a gap of at most 15 minutes of killing ...
R.GRIND_GAP = 0.35                     -- ... and at most this share of the level
local function zeroDiff(p)
  if p <= 7 then return 5 elseif p <= 9 then return 6 elseif p <= 11 then return 7 elseif p <= 15 then return 8
  elseif p <= 19 then return 9 elseif p <= 29 then return 11 elseif p <= 39 then return 12 elseif p <= 44 then return 13
  elseif p <= 49 then return 14 elseif p <= 54 then return 15 end
  return 16
end
function R.MobXP(p, m)
  local base = p * 5 + 45
  if m >= p then return base * (1 + 0.05 * math.min(m - p, 4)) end
  return math.max(0, base * (1 - (p - m) / zeroDiff(p)))
end
-- the mobs to grind near you: the kill objectives of quests of about your level in your zone (the nearest spot)
local function grindSpot(sim)
  if not sim.pos then return nil end
  local best, bd
  for _, q in ipairs(R.all) do
    if q.oz == sim.pos.z and not q.inst and not q.eliteLvl and q.lvl and q.lvl >= sim.lvl - 2 and q.lvl <= sim.lvl + 1 then
      for _, o in ipairs(q.o or {}) do
        if o.t == "kill" and o.c and o.name then
          local d = pdist(sim.pos, { z = q.oz, x = o.c[1], y = o.c[2] })
          if not bd or d < bd then best, bd = { z = q.oz, x = o.c[1], y = o.c[2], mob = o.name, lvl = q.lvl }, d end
        end
      end
    end
  end
  return best, bd
end
R.grindSpot = grindSpot

function R.Plan(ctx, maxSteps)
  R.Prepare()
  if ctx.level >= (OFA.MAX_LEVEL or 60) then
    return { steps = {}, xp = 0, seconds = 0, startLevel = ctx.level, endLevel = ctx.level, bundles = 0, capped = true }
  end
  ctx.nearZones = R.NearZones(ctx)
  maxSteps = maxSteps or 30
  local profile = ctx.profile
  local sim = {
    lvl = ctx.level, xp = ctx.xp or 0, xpMax = ctx.xpMax,
    completed = U.copy(ctx.completed), active = U.copy(ctx.active), pos = ctx.pos, relax = 0, rep = U.copy(ctx.rep or {}),
    zone = (ctx.pos and OFA.Zones[ctx.pos.z] and not OFA.Zones[ctx.pos.z].hub) and ctx.pos.z or nil,
  }
  local steps, totalXP, totalT, bi = {}, 0, 0, 0
  local events = {}
  local totTravel, totWork, totFixed = 0, 0, 0
  local startLvl = sim.lvl
  -- quest log slots taken now (old quests and quests outside the database included) and the limit
  sim.log = ctx.logUsed or U.count(ctx.active)
  R.logMax = ctx.logMax or 20
  R.logStart = sim.log
  sim.dropped = U.copy(ctx.dropped or {})

  -- full quest log: abandon what is no longer worth it (grey quests first; with nothing else to do, the lowest
  -- ones in the log), so the route can take new quests. Each one becomes an "abandon" step.
  local function abandon(steps, bi, totalT, all)
    if sim.log < (R.logMax or 20) - 2 then return totalT, 0 end
    local grey = sim.lvl - R.GreenRange(sim.lvl)
    local list = {}
    for id, a in pairs(sim.active) do
      local q = OFA.Data.quests[id]
      if q and not ctx.ignored[id] and (all or ((q.lvl or sim.lvl) < grey)) and not (q.inst and all) then
        list[#list + 1] = q
      end
    end
    table.sort(list, function(a, b)
      local ca, cb = sim.active[a.id].complete and 1 or 0, sim.active[b.id].complete and 1 or 0
      if ca ~= cb then return ca < cb end
      if (a.lvl or 0) ~= (b.lvl or 0) then return (a.lvl or 0) < (b.lvl or 0) end
      return a.id < b.id
    end)
    local n = 0
    for _, q in ipairs(list) do
      if sim.log <= (R.logMax or 20) - (all and 3 or 5) then break end
      local at = sim.pos or q.P
      totalT = totalT + 5
      steps[#steps + 1] = { kind = "abandon", q = q.id, name = q.name, qlvl = q.lvl, z = at.z, x = at.x, y = at.y,
        lvl = sim.lvl, b = bi, t = totalT }
      sim.active[q.id] = nil
      sim.dropped[q.id] = true
      sim.log = sim.log - 1
      n = n + 1
    end
    return totalT, n
  end

  -- 1) turn-ins ALREADY COMPLETE near the player (e.g. the NPC in front of you): first step, they cost nothing
  R.SetLevel(sim.lvl)
  -- zones whose flight point you know (a copy: the plan learns new ones as it goes); nil = all
  sim.known = ctx.known and U.copy(ctx.known) or nil
  if sim.known and sim.pos then sim.known[sim.pos.z] = true end
  R.SetTraveller(ctx, sim.known)
  if sim.pos then
    local imm = {}
    for _, q in ipairs(R.all) do
      local a = sim.active[q.id]
      if a and a.complete and not ctx.ignored[q.id] and q.F and pdist(sim.pos, q.F) <= IMMEDIATE_YD then
        imm[#imm + 1] = { q = q, state = "ready", refs = {} }
      end
    end
    if #imm > 0 then
      local e = evaluate(imm, sim.pos, ctx, sim.lvl, true)
      bi = bi + 1
      emit(steps, e, sim, bi, ctx, totalT, events)
      totalXP, totalT = totalXP + e.xp, totalT + e.time
      totTravel, totWork, totFixed = totTravel + e.travel, totWork + e.work, totFixed + e.fixed
      sim.pos = e.endpos or sim.pos
      for _, c in ipairs(imm) do
        sim.completed[c.q.id] = true
        sim.active[c.q.id] = nil
        gainRep(sim, c.q)
        sim.log = sim.log - 1
      end
      gainXP(sim, e.xp * (1 + R.MOB_XP_FACTOR))
    end
    -- quests offered right where you stand (e.g. by the NPC you just turned in to): take them now, otherwise the route
    -- may walk away and come back for them. Not grey ones, not breadcrumbs to elsewhere, and only with room in the log.
    local here = {}
    for _, q in ipairs(R.all) do
      if not (ctx.ignored[q.id] or sim.dropped[q.id]) and q.P and pdist(sim.pos, q.P) <= HERE_YD and R.eligible(q, ctx, sim)
         and not isBreadcrumb(q) and (q.lvl or sim.lvl) >= sim.lvl - R.GreenRange(sim.lvl) then
        here[#here + 1] = q
      end
    end
    table.sort(here, function(a, b) return a.id < b.id end)
    if #here > 0 then bi = bi + 1 end
    for _, q in ipairs(here) do
      if sim.log >= (R.logMax or 20) - 2 then break end
      totalT, totFixed = totalT + PICKUP_SEC, totFixed + PICKUP_SEC
      steps[#steps + 1] = { kind = "pickup", q = q.id, name = q.name, qlvl = q.lvl, who = q.s and q.s.n,
        turn = q.f and q.f.n, z = q.P.z, x = q.P.x, y = q.P.y, lvl = sim.lvl, b = bi, t = totalT }
      sim.active[q.id] = { complete = false }
      sim.log = sim.log + 1
    end
  end

  while #steps < maxSteps and bi < 80 do
    U.Yield()
    R.SetLevel(sim.lvl)
    if ctx.stopLevel and sim.lvl >= ctx.stopLevel then break end
    local dropped
    totalT, dropped = abandon(steps, bi + 1, totalT, false)
    if dropped > 0 then bi = bi + 1 end
    local cands = collect(ctx, sim)
    if #cands == 0 then
      if sim.relax == 0 then
        sim.relax = 3          -- no quests in range: widen the level limit
        cands = collect(ctx, sim)
      end
      if #cands == 0 then break end
    end

    local vals = {}
    for ci, c in ipairs(cands) do
      if ci % 8 == 0 then U.Yield() end
      c.refs = refsOf(c)
      local e = evaluate({ c }, sim.pos, ctx, sim.lvl, false, homeOf(c))
      c.val = e.xp / math.max(e.time, 10)
      if c.state == "avail" then vals[#vals + 1] = c.val end
    end
    local thr = profile.skipFrac * U.median(vals)
    local seeds = {}
    for _, c in ipairs(cands) do
      c.w = weightOf(c, profile)
      c.score = c.val * c.w
      c.ok = (c.state ~= "avail") or c.val >= thr
      -- a breadcrumb does not start a group by itself: it rides along with the group around its turn-in.
      -- Exception: one that unlocks quests (chain opener), otherwise what it opens would never become available.
      local crumb = c.state == "avail" and isBreadcrumb(c.q) and not OFA.Followups[c.q.id]
      if c.ok and not crumb and not c.extra then seeds[#seeds + 1] = c end
    end
    -- Focus: only the R.FOCUS zones with the most XP still to do (plus the one you are in) start a group of quests.
    -- With many zones of the same levels chosen, the route otherwise hops between them for a quest or two each.
    if R.FOCUS and #seeds > 0 then
      local zx = {}
      for _, c in ipairs(seeds) do
        local h = homeOf(c)
        local Z = h and OFA.Zones[h]
        if h and not (Z and Z.hub) and not c.q.inst and not c.q.classQ then zx[h] = (zx[h] or 0) + (c.q.xp or c.val or 0) end
      end
      local order = {}
      for h in pairs(zx) do order[#order + 1] = h end
      table.sort(order, function(a, b) if zx[a] ~= zx[b] then return zx[a] > zx[b] end return a < b end)
      local keep = {}
      for i = 1, math.min(R.FOCUS, #order) do keep[order[i]] = true end
      if sim.zone then keep[sim.zone] = true end
      local f = {}
      for _, c in ipairs(seeds) do
        local h = homeOf(c)
        local Z = h and OFA.Zones[h]
        if not h or keep[h] or (Z and Z.hub) or c.q.inst or c.q.classQ or c.state ~= "avail" then f[#f + 1] = c end
      end
      if #f > 0 then seeds = f end
    end
    if #seeds == 0 then
      for _, c in ipairs(cands) do if not c.extra then seeds[#seeds + 1] = c end end
      if #seeds == 0 then seeds = cands end
    end
    table.sort(seeds, function(a, b)
      if a.score ~= b.score then return a.score > b.score end
      return a.q.id < b.q.id
    end)

    -- "Finish where you are": besides the best seeds overall, the best seeds of the current zone are evaluated.
    -- The route leaves the zone only if the bundle elsewhere clearly yields more (R.STAY) than what is left here.
    local here = sim.zone
    local tried, list = {}, {}
    local nd = 0
    for _, c in ipairs(seeds) do
      if nd >= TOP_SEEDS then break end
      if not c.q.inst then list[#list + 1] = c; tried[c] = true; nd = nd + 1 end
    end
    if here then
      local n = 0
      for _, c in ipairs(seeds) do
        if n >= 6 then break end
        if not tried[c] and not c.q.inst and homeOf(c) == here then list[#list + 1] = c; tried[c] = true; n = n + 1 end
      end
    end
    -- seeds that start near you: always evaluated, for the "clear the area" rule below
    local function startPt(c)
      if c.state == "avail" then return c.q.P end
      if c.state == "ready" then return c.q.F end
      return c.q.O or c.q.P
    end
    if sim.pos then
      local n = 0
      for _, c in ipairs(seeds) do
        if n >= 6 then break end
        local p0 = startPt(c)
        if not tried[c] and not c.q.inst and p0 and p0.z == sim.pos.z and pdist(sim.pos, p0) <= LOCAL_YD then
          list[#list + 1] = c; tried[c] = true; n = n + 1
        end
      end
    end
    -- richness: how much there is to do in each zone (going to a zone for 1-2 quests is not worth it)
    local rich = {}
    for _, c in ipairs(cands) do
      local h = homeOf(c)
      if h then rich[h] = (rich[h] or 0) + 1 end
    end
    local bestE, bestBatch, bestScore, bestHome, inE, inBatch, inScore
    local locE, locBatch, locScore, locHome
    -- the best bundle on the continent you are on (a trip to the other continent and back costs a lot of time)
    local function contOf(z) local Z = z and OFA.Zones[z]; return Z and Z.cont end
    local myCont = sim.pos and contOf(sim.pos.z)
    local ctE, ctBatch, ctScore, ctHome
    R.logStart = sim.log
    for _, seed in ipairs(list) do
      U.Yield()
      local batch, e, home = buildBundle(seed, cands, sim.pos, ctx, sim.lvl, profile.keepFrac)
      if e.peak <= R.LogCap() then
      local sc = (e.xp / math.max(e.time, 10)) * seed.w
      if home and home ~= here and R.RICH then
        local n = rich[home] or 0
        local Z = OFA.Zones[home]
        if not (Z and Z.hub) then sc = sc * math.min(R.RICH_MAX, R.RICH_BASE + R.RICH_STEP * n) end
      end
      if not bestScore or sc > bestScore then bestE, bestBatch, bestScore, bestHome = e, batch, sc, home end
      if here and home == here and (not inScore or sc > inScore) then inE, inBatch, inScore = e, batch, sc end
      local f0 = e.seq and e.seq[1]
      if myCont and f0 and contOf(f0.pt.z) == myCont and (not ctScore or sc > ctScore) then ctE, ctBatch, ctScore, ctHome = e, batch, sc, home end
      local first = e.seq and e.seq[1]
      local isLocal = sim.pos and first and first.pt.z == sim.pos.z and pdist(sim.pos, first.pt) <= LOCAL_YD
      if isLocal and (not locScore or sc > locScore) then locE, locBatch, locScore, locHome = e, batch, sc, home end
      end
    end
    if ctx.dungeons ~= false then
      for _, db in ipairs(dungeonBundles(cands, sim.pos, ctx, sim.lvl, profile)) do
        if db.e.peak <= R.LogCap() and (not bestScore or db.score > bestScore) then bestE, bestBatch, bestScore, bestHome = db.e, db.batch, db.score, false end
      end
    end
    if inScore and bestScore and inScore >= R.STAY * bestScore then bestE, bestBatch, bestScore, bestHome = inE, inBatch, inScore, here end
    -- stay on your continent unless the other one is much better (R.CONT_STAY)
    if ctScore and bestE and bestE ~= ctE then
      local f = bestE.seq and bestE.seq[1]
      if f and contOf(f.pt.z) ~= myCont and ctScore >= R.CONT_STAY * bestScore then bestE, bestBatch, bestScore, bestHome = ctE, ctBatch, ctScore, ctHome end
    end
    -- clear the area: if the chosen bundle starts far away and a bundle starting near you yields enough, do that first
    if locScore and bestE and bestE ~= locE then
      local f = bestE.seq and bestE.seq[1]
      local far = f and sim.pos and (f.pt.z ~= sim.pos.z or pdist(sim.pos, f.pt) > LOCAL_YD)
      if far and locScore >= R.LOCAL_KEEP * bestScore then bestE, bestBatch, bestScore, bestHome = locE, locBatch, locScore, locHome end
    end
    -- grind instead of a long trip: when the best thing to do is far away (another zone) and killing mobs of your
    -- level right here gives at least as much XP per hour, kill them until the next level (RXP-style "grind to X")
    local spot, spotD
    if bestE and sim.pos and sim.lvl < (OFA.MAX_LEVEL or 60) and not (ctx.stopLevel and sim.lvl >= ctx.stopLevel) then
      local f = bestE.seq and bestE.seq[1]
      if f and f.pt.z ~= sim.pos.z then spot, spotD = grindSpot(sim) end
    end
    -- only to fill a small gap: the last part of a level, once per level
    local levelXP = sim.xpMax or OFA.XP.toNext[sim.lvl] or 0
    local need = levelXP - sim.xp
    local grindRate = spot and R.MobXP(sim.lvl, spot.lvl) / R.GRIND_KILL_SEC or 0
    if spot and spotD <= 1500 and grindRate > 0 and grindRate >= bestScore and sim.grindLvl ~= sim.lvl
        and need <= R.GRIND_GAP * levelXP and need / grindRate <= R.GRIND_MAX_SEC then
      sim.grindLvl = sim.lvl
      local secs = need / grindRate
      local walk = travel(sim.pos, spot)
      bi = bi + 1
      totalT = totalT + walk + secs
      local xp = grindRate * secs
      steps[#steps + 1] = { kind = "grind", z = spot.z, x = spot.x, y = spot.y, lvl = sim.lvl, b = bi, t = totalT,
        xp = xp, inst = spot.mob, toLevel = sim.lvl + 1 }
      totalXP = totalXP + xp
      totTravel, totWork = totTravel + walk, totWork + secs
      sim.pos = spot
      gainXP(sim, xp)
    elseif not bestBatch then
      -- only quests not doable now are left (e.g. a dungeon with a single quest): widen the level limit and retry;
      -- still nothing and the log is full: abandon the lowest quests in it and retry
      if sim.relax == 0 then sim.relax = 3
      else
        local n
        totalT, n = abandon(steps, bi + 1, totalT, true)
        if n == 0 then break end
        bi = bi + 1
      end
    else

    bestE = evaluate(bestBatch, sim.pos, ctx, sim.lvl, true, bestHome or nil)      -- optimized order (2-opt) for the chosen bundle
    bi = bi + 1
    emit(steps, bestE, sim, bi, ctx, totalT, events)
    totalXP = totalXP + bestE.xp
    totalT = totalT + bestE.time
    totTravel, totWork, totFixed = totTravel + bestE.travel, totWork + bestE.work, totFixed + bestE.fixed
    sim.pos = bestE.endpos or sim.pos
    for _, nd in ipairs(bestE.seq) do R.Learn(nd.pt.z) end      -- every zone you go through: flight point learned
    do
      local Z = sim.pos and OFA.Zones[sim.pos.z]
      if Z and not Z.hub then sim.zone = sim.pos.z end
    end
    for _, c in ipairs(bestBatch) do
      if bestE.deferred[c.q.id] then
        sim.active[c.q.id] = { complete = true }        -- done, to turn in when you pass by
      else
        sim.completed[c.q.id] = true
        sim.active[c.q.id] = nil
        gainRep(sim, c.q)
      end
    end
    totalXP = totalXP - bestE.xp + bestE.gain
    sim.log = bestE.logEnd
    gainXP(sim, bestE.gain * (1 + R.MOB_XP_FACTOR))
    sim.relax = 0
    end
  end

  return { steps = steps, xp = totalXP, seconds = totalT, startLevel = startLvl, endLevel = sim.lvl, endXP = sim.xp, bundles = bi,
    events = events, known = sim.known, dropped = sim.dropped,
    travelSeconds = totTravel, workSeconds = totWork, fixedSeconds = totFixed }
end
