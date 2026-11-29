local ADDON, OFA = ...
-- Flight points, a pass of the route builder (after the reordering, before the Hearthstone): the first time the
-- route goes into a zone with a flight master of your faction whose flight point you don't know, it adds a step
-- "Unlock the flight point" at the best moment of that first visit (the smallest detour). The route already counts
-- on that flight point for the trips that follow: this step makes sure you really get it.
-- Route records: { "flight", nil, z, x, y, lvl, bundle, t, nil, flight master's name }.
local FP = {}
OFA.FlightPoints = FP

local TALK = 8          -- seconds: talking to the flight master

local function pt(r) return { z = r[3], x = r[4], y = r[5] } end

-- flight masters by zone, for your faction: { [zone] = { z, x, y, name } } (the first one of the zone)
local function masters(faction)
  local out = {}
  for _, e in ipairs((OFA.Services and OFA.Services.flight) or {}) do
    if (e[5] == "AH" or e[5] == faction) and not out[e[1]] then out[e[1]] = { z = e[1], x = e[2], y = e[3], name = e[4] } end
  end
  return out
end

-- steps: route records in order. opts: { faction, known = { [zone] = true } (flight points you already have) }.
-- Returns the new records, the total time, the seconds added.
function FP.Apply(steps, opts)
  opts = opts or {}
  local R = OFA.Router
  local fm = masters(opts.faction or "A")
  local known = {}
  for z in pairs(opts.known or {}) do known[z] = true end
  -- first visit of each zone: the run of consecutive steps from the first step there
  local insertAt, extraOf = {}, {}
  local n, k = #steps, 1
  while k <= n do
    local z = steps[k][3]
    local j = k
    while j < n and steps[j + 1][3] == z do j = j + 1 end
    local m = fm[z]
    if m and not known[z] then
      known[z] = true
      -- best place in the visit: before step i (i = k..j+1, j+1 = when leaving), smallest detour
      R.SetLevel(steps[k][6] or 1)
      local bestI, bestD
      for i = k, math.min(j + 1, n) do
        local b = pt(steps[i])
        local a = steps[i - 1] and pt(steps[i - 1])
        local d = a and (R.travel(a, m) + R.travel(m, b) - R.travel(a, b)) or R.travel(m, b)
        if not bestD or d < bestD then bestI, bestD = i, d end
      end
      insertAt[bestI] = insertAt[bestI] or {}
      table.insert(insertAt[bestI], m)
      extraOf[m] = math.max(0, bestD) + TALK
    elseif not m then
      known[z] = true
    end
    k = j + 1
  end
  local out, shift = {}, 0
  for i = 1, n do
    local r = steps[i]
    for _, m in ipairs(insertAt[i] or {}) do
      local before = steps[i - 1]
      local t0 = (before and before[8] or 0) + shift
      -- you are at the flight master after the trip from the step before (the rest of the route is later by the detour)
      R.SetLevel(r[6] or 1)
      local arrive = before and R.travel({ z = before[3], x = before[4], y = before[5] }, m) or 0
      shift = shift + extraOf[m]
      out[#out + 1] = { "flight", nil, m.z, m.x, m.y, r[6], r[7], math.floor(t0 + arrive + TALK + 0.5), nil, m.name }
    end
    out[#out + 1] = { r[1], r[2], r[3], r[4], r[5], r[6], r[7], math.floor((r[8] or 0) + shift + 0.5), r[9], r[10], r[11] }
  end
  local last = out[#out]
  return out, (last and last[8] or 0), shift
end
