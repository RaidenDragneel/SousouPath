local ADDON, OFA = ...
local Tr = OFA.T
local R = OFA.Router
local H = {}
OFA.Hints = H

local COMPASS = { "N", "NE", "E", "SE", "S", "SW", "W", "NW" }

-- direction (compass) from point a to point b on the same map (x east, y south)
function H.Compass(a, b)
  local dx, dy = b.x - a.x, b.y - a.y
  local ang = math.deg(math.atan2(dx, -dy)) % 360
  return COMPASS[math.floor((ang + 22.5) / 45) % 8 + 1]
end

local function zoneName(z)
  local Z = OFA.Zones[z]
  return Z and Z.name or "?"
end

-- "Teldrassil 56, 61  -  340 yd NE" (distance and direction only if you are in the same zone)
function H.Where(pt, pos)
  if not pt then return Tr("coordinates unknown") end
  local t = string.format("%s %.0f, %.0f", zoneName(pt.z), pt.x, pt.y)
  if pos and pos.z == pt.z then
    local yd = R.dist(pos, pt)
    if yd < 1e8 then t = t .. string.format(Tr("  -  %d yd %s"), yd, H.Compass(pos, pt)) end
  end
  return t
end

-- point nearest to pos among an objective's spots (or the center if you are not in the zone)
local function nearestPoint(o, zone, pos)
  local best, bd
  if o.p and zone then
    for _, pt in ipairs(o.p) do
      local p = { z = zone, x = pt[1], y = pt[2] }
      local d = pos and R.dist(pos, p) or 0
      if not bd or d < bd then best, bd = p, d end
    end
  end
  if not best and o.c and zone then best = { z = zone, x = o.c[1], y = o.c[2] } end
  return best
end

local VERB = OFA.TT({ kill = "Kill", item = "Collect", obj = "Use / collect", trigger = "Reach" })

-- Hints for a quest by state: "todo" (to pick up), "doing" (in progress), "ready" (to turn in).
-- Returns a list of { text, tone } with tone = "npc" | "info" | "dim".
function H.Lines(q, state, ctx)
  local out = {}
  local pos = ctx and ctx.pos
  local function add(text, tone) out[#out + 1] = { text = text, tone = tone or "info" } end
  if state == "todo" then
    add(Tr("Pick it up from: ") .. (q.s and q.s.n or "?"), "npc")
    add(H.Where(q.P, pos))
    if q.f and q.f.n then add(Tr("Then turn in to: ") .. q.f.n .. "  (" .. zoneName(q.f.z) .. ")", "dim") end
  elseif state == "ready" then
    add(Tr("Turn it in to: ") .. (q.f and q.f.n or "?"), "npc")
    add(H.Where(q.F, pos))
  else
    local act = ctx and ctx.active and ctx.active[q.id]
    local objs = act and act.objectives
    local shown = 0
    for i, o in ipairs(q.o or {}) do
      if shown >= 4 then break end
      local cnt = objs and objs[i] and objs[i].have and objs[i].need and (objs[i].have .. "/" .. objs[i].need) or nil
      if not (objs and objs[i] and objs[i].done) then
        shown = shown + 1
        add((VERB[o.t] or Tr("Objective")) .. ": " .. (o.name or "?") .. (cnt and ("  " .. cnt) or ""), "npc")
        local pt = nearestPoint(o, q.oz, pos)
        if pt then
          local extra = (o.p and #o.p > 1) and string.format(Tr("  (%d areas)"), #o.p) or ""
          add(H.Where(pt, pos) .. extra)
        elseif q.inst and OFA.DungeonById[q.inst] then
          add(Tr("Inside: ") .. OFA.DungeonById[q.inst].name .. "  -  " .. H.Where(OFA.DungeonById[q.inst].entrance, pos))
        else
          add(Tr("Area not listed in the database"), "dim")
        end
      end
    end
    if q.inst and OFA.DungeonById[q.inst] and shown == 0 then
      add(Tr("Inside: ") .. OFA.DungeonById[q.inst].name, "npc")
      add(H.Where(OFA.DungeonById[q.inst].entrance, pos))
    end
    if q.f and q.f.n then add(Tr("Then turn in to: ") .. q.f.n .. "  (" .. H.Where(q.F, pos) .. ")", "dim") end
  end
  return out
end

-- travel modes between zones (for the journey line in the box)
H.MODE = OFA.TT({ walk = "on foot", boat = "boat", zeppelin = "zeppelin", tram = "tram", skycutter = "skycutter" })
