local ADDON, OFA = ...
-- New version notice: players with the addon tell each other their version (addon messages in the guild and the
-- group, nothing in the chat). When someone has a newer one, one line in the chat, once a session:
-- "A newer version (x) is available on CurseForge. You are using y." Remembered for the next logins.
local V = {}
local Tr = OFA.T
OFA.Version = V

local PREFIX = "SousouPath"
local meta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
OFA.VERSION = (meta and meta(ADDON, "Version")) or "0"

-- "1.0.12" -> comparable numbers; nil if it is not a version
local function parse(v)
  if type(v) ~= "string" or not v:match("^%d+[%.%d]*$") then return nil end
  local t = {}
  for n in v:gmatch("%d+") do t[#t + 1] = tonumber(n) end
  return t
end
-- true if version a is newer than version b
function V.Newer(a, b)
  local x, y = parse(a), parse(b)
  if not (x and y) then return false end
  for i = 1, math.max(#x, #y) do
    local p, q = x[i] or 0, y[i] or 0
    if p ~= q then return p > q end
  end
  return false
end

local told = false
local function notify(newest)
  if told or not V.Newer(newest, OFA.VERSION) then return end
  told = true
  OFA.Say(string.format(Tr("A newer version (%s) is available on CurseForge. You are using %s."), newest, OFA.VERSION))
end

local function send(channel, target)
  if not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return end
  pcall(C_ChatInfo.SendAddonMessage, PREFIX, "V:" .. OFA.VERSION, channel, target)
end

local lastGroup, lastGuild, replied = 0, 0, {}
-- tell the guild and the group your version (at most every few minutes)
function V.Announce()
  local now = GetTime and GetTime() or 0
  if IsInGuild and IsInGuild() and now - lastGuild > 300 then lastGuild = now; send("GUILD") end
  if now - lastGroup > 120 then
    if IsInRaid and IsInRaid() then lastGroup = now; send("RAID")
    elseif IsInGroup and IsInGroup() then lastGroup = now; send("PARTY") end
  end
end

-- a message from another player: theirs newer -> notice; theirs older -> tell them yours (once per player)
function V.OnMessage(prefix, text, channel, sender)
  if prefix ~= PREFIX then return end
  if issecretvalue and (issecretvalue(text) or issecretvalue(sender)) then return end
  if type(text) ~= "string" then return end
  local v = text:match("^V:(.+)$")
  if not parse(v) then return end
  if V.Newer(v, OFA.VERSION) then
    if SousouPathDB and (not SousouPathDB.newest or V.Newer(v, SousouPathDB.newest)) then SousouPathDB.newest = v end
    notify(v)
  elseif V.Newer(OFA.VERSION, v) and type(sender) == "string" and not replied[sender] then
    replied[sender] = true
    send("WHISPER", sender)
  end
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function(_, event, ...)
  if event == "PLAYER_LOGIN" then
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then C_ChatInfo.RegisterAddonMessagePrefix(PREFIX) end
    f:RegisterEvent("CHAT_MSG_ADDON")
    f:RegisterEvent("GROUP_ROSTER_UPDATE")
    f:RegisterEvent("PLAYER_GUILD_UPDATE")
    -- a newer version seen in an earlier session (and not installed since)
    local seen = SousouPathDB and SousouPathDB.newest
    if seen and not V.Newer(seen, OFA.VERSION) then SousouPathDB.newest = nil end
    if C_Timer then
      C_Timer.After(10, function()
        if SousouPathDB and SousouPathDB.newest then notify(SousouPathDB.newest) end
        V.Announce()
      end)
    end
  elseif event == "CHAT_MSG_ADDON" then
    V.OnMessage(...)
  else
    V.Announce()
  end
end)
