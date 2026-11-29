local ADDON, OFA = ...
-- Hearthstone, last pass of the route builder (after the reordering):
--   * "Set your Hearthstone" at an inn when the route will come back to that place after a long trip;
--   * "Use your Hearthstone" for that trip back, when the stone is ready and it saves time.
-- The cooldown is 60 minutes (Classic) unless the game told us another one (SousouPathDB.hearthCD, read when you use
-- the stone). Route records: { kind, q, z, x, y, lvl, bundle, t, xp, extra } with kind "bind" / "hearth" and
-- extra = the innkeeper's name.
local H = {}
OFA.Hearth = H

H.ITEM = 6948                  -- Hearthstone
local CAST, BIND = 15, 25      -- seconds: cast (10 s + loading), talking to the innkeeper
local INN_NEAR = 150           -- yards: the route passes by the inn
local BACK_NEAR = 300          -- yards: a later step is "back at the inn"
local LOOKAHEAD = 60           -- steps searched ahead for a way back
local MIN_SAVE = 180           -- seconds: a hearth trip must save at least this much

local function pt(r) return { z = r[3], x = r[4], y = r[5] } end

local function inns(faction)
  local out = {}
  for _, e in ipairs((OFA.Services and OFA.Services.innkeeper) or {}) do
    if e[5] == "AH" or e[5] == faction then out[#out + 1] = { z = e[1], x = e[2], y = e[3], name = e[4] } end
  end
  return out
end

local function nearestInn(list, p)
  local best, bd
  for _, inn in ipairs(list) do
    if inn.z == p.z then
      local d = OFA.Router.dist(p, inn)
      if d <= INN_NEAR and (not bd or d < bd) then best, bd = inn, d end
    end
  end
  return best
end

function H.Cooldown()
  local cd = SousouPathDB and tonumber(SousouPathDB.hearthCD)
  return (cd and cd > 60) and cd or 3600
end

-- steps: route records in order (times from the route start). opts: { faction, readyIn (seconds until the stone is
-- ready, default 0), bind (current inn {z,x,y,name} or nil) }. Returns the new records, the total time, saved seconds.
function H.Apply(steps, opts)
  opts = opts or {}
  local R = OFA.Router
  local list = inns(opts.faction or "A")
  if #list == 0 or #steps < 3 then return steps, (steps[#steps] and steps[#steps][8] or 0), 0 end
  local cd = H.Cooldown()
  local bind = opts.bind
  local readyAt = opts.readyIn or 0
  local out, shift, saved = {}, 0, 0      -- shift: how much later (+) or earlier (-) the rest of the route now is
  local n = #steps
  for k = 1, n do
    if k % 64 == 0 then OFA.Util.Yield() end
    local r = steps[k]
    local prev = steps[k - 1]
    local t = (r[8] or 0) + shift
    -- 1) use the stone for a long trip back to the inn
    local depart = prev and ((prev[8] or 0) + shift)
    if prev and bind and depart >= readyAt then
      R.SetLevel(r[6] or 1)
      local leg = R.travel(pt(prev), pt(r))
      local viaHearth = CAST + R.travel(bind, pt(r))
      if leg - viaHearth >= MIN_SAVE then
        out[#out + 1] = { "hearth", nil, bind.z, bind.x, bind.y, r[6], r[7], math.floor(depart + CAST + 0.5), nil, bind.name }
        shift = shift - (leg - viaHearth)
        saved = saved + (leg - viaHearth)
        readyAt = depart + cd
        t = (r[8] or 0) + shift
      end
    end
    out[#out + 1] = { r[1], r[2], r[3], r[4], r[5], r[6], r[7], math.floor((r[8] or 0) + shift + 0.5), r[9], r[10], r[11] }
    -- 2) set the stone here if the route comes back here after a long trip, soon enough to use it
    local here = pt(r)
    local inn = nearestInn(list, here)
    if inn and not (bind and bind.z == inn.z and R.dist(bind, inn) < BACK_NEAR) then
      for m = k + 2, math.min(n, k + LOOKAHEAD) do
        local rm, pm = steps[m], steps[m - 1]
        if rm[3] == inn.z and R.dist(pt(rm), inn) <= BACK_NEAR then
          R.SetLevel(rm[6] or 1)
          local leg = R.travel(pt(pm), pt(rm))
          local tm = (rm[8] or 0) + shift
          if leg - (CAST + R.travel(inn, pt(rm))) >= MIN_SAVE + BIND and tm >= readyAt then
            shift = shift + BIND
            out[#out + 1] = { "bind", nil, inn.z, inn.x, inn.y, r[6], r[7], math.floor(t + BIND + 0.5), nil, inn.name }
            bind = inn
          end
          break
        end
      end
    end
  end
  local last = out[#out]
  return out, (last and last[8] or 0), saved
end
