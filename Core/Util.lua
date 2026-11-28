local ADDON, OFA = ...
local U = {}
OFA.Util = U

function U.dist(ax, ay, bx, by)
  local dx, dy = ax - bx, ay - by
  return math.sqrt(dx * dx + dy * dy)
end

function U.copy(t)
  local r = {}
  for k, v in pairs(t) do r[k] = v end
  return r
end

function U.count(t)
  local n = 0
  for _ in pairs(t) do n = n + 1 end
  return n
end

-- bit test without the bit library (Questie masks: races/classes)
function U.hasBit(mask, bit)
  return math.floor((mask or 0) / bit) % 2 == 1
end

function U.median(list)
  local n = #list
  if n == 0 then return 0 end
  local t = {}
  for i = 1, n do t[i] = list[i] end
  table.sort(t)
  if n % 2 == 1 then return t[(n + 1) / 2] end
  return (t[n / 2] + t[n / 2 + 1]) / 2
end

function U.fmtTime(sec)
  sec = math.floor(sec + 0.5)
  return string.format("%d:%02d", math.floor(sec / 60), sec % 60)
end
