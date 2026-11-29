-- Master list version announcements between Black Ledger users.
--
-- Only the version number travels ("V:13:2026-12-01:143" = version, date,
-- player count). The list itself always comes from GitHub, so nobody can
-- push a list into other people's addons. When someone reports a newer
-- version, you are told where to get it.
--
--   login            -> announce to guild
--   joining a group  -> announce to party / raid / instance
--   master imported  -> announce to guild and group
--   hear an older version -> one of the newer users answers (random delay,
--                            skipped if someone else answered first)
--
-- Guards against a fake "v999": dates in the future and jumps of more than
-- MAX_JUMP versions are ignored, and every notice names who reported it.
-- The top half is plain Lua (tested); the rest only runs in the game.

local _, ns = ...
ns = ns or {}

local Sync = {}
ns.Sync = Sync

Sync.PREFIX = "BlackLedger"
Sync.MAX_JUMP = 20
Sync.THROTTLE = 60

function Sync.Encode(version, date, count)
    return ("V:%d:%s:%d"):format(version or 0, date or "-", count or 0)
end

function Sync.Decode(msg)
    if type(msg) ~= "string" then return nil end
    local v, d, c = msg:match("^V:(%d+):([%d%-]+):(%d+)$")
    if not v then return nil end
    return { version = tonumber(v), date = d ~= "-" and d or nil, count = tonumber(c) }
end

-- Is this report believable enough to tell the user about?
function Sync.IsPlausible(info, mine, today)
    if not info or info.version <= 0 then return false end
    if info.date and today and info.date > today then return false end
    if mine > 0 and info.version > mine + Sync.MAX_JUMP then return false end
    if mine == 0 and info.version > 500 then return false end
    return true
end

-- What to do with a report: "newer", "older" (answer it) or "same".
function Sync.Compare(info, mine)
    if info.version > mine then return "newer" end
    if info.version < mine then return "older" end
    return "same"
end

if not ns.On then return end -- outside the game (tests) stop here

--------------------------------------------------------------------------
-- In game
--------------------------------------------------------------------------

local Names = ns.Names

local lastSent, heard, notified = {}, {}, {}
local registered = false

local function Enabled()
    return ns.db and ns.db.settings.syncVersion
end

local function Count(t)
    local n = 0
    for _ in pairs(t) do n = n + 1 end
    return n
end

local function MyInfo()
    local m = ns.db.master
    return m.version or 0, m.date, Count(m.entries)
end

local function GroupChannel()
    if IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then return "INSTANCE_CHAT" end
    if IsInRaid() then return "RAID" end
    if IsInGroup() then return "PARTY" end
end

function Sync.Send(channel, force)
    if not Enabled() or not registered or not channel then return end
    if channel == "GUILD" and not IsInGuild() then return end
    local now = GetTime()
    if not force and lastSent[channel] and now - lastSent[channel] < Sync.THROTTLE then return end
    lastSent[channel] = now
    C_ChatInfo.SendAddonMessage(Sync.PREFIX, Sync.Encode(MyInfo()), channel)
    ns.Debug("announced master v%d to %s", (MyInfo()), channel)
end

function Sync.AnnounceAll(force)
    Sync.Send("GUILD", force)
    Sync.Send(GroupChannel(), force)
end

local function Notify(info, sender)
    local newest = ns.db.master.newest
    if not newest or info.version > newest.version then
        ns.db.master.newest = { version = info.version, date = info.date, from = sender, seen = time() }
        ns.Match.Rebuild()
    end
    if notified[info.version] then return end
    notified[info.version] = true
    local mine = ns.db.master.version or 0
    ns.Print("|cffffd100Master list v%d%s is out|r (you have %s), reported by %s.",
        info.version, info.date and (" (" .. info.date .. ")") or "",
        mine > 0 and ("v" .. mine) or "none", sender or "someone")
    ns.Print("Get it from %s and paste it into |cffffffff/blackledger import|r.", ns.LINKS.master)
end

local function SelfKey()
    return Names.Key(Names.Self())
end

local function OnAddonMessage(prefix, msg, channel, sender)
    if prefix ~= Sync.PREFIX or not Enabled() then return end
    local info = Sync.Decode(msg)
    if not info then return end

    local senderName = sender and (Ambiguate and Ambiguate(sender, "none") or sender)
    local first, surname = Names.Normalize(senderName)
    if Names.Key(first, surname) == SelfKey() or (first and not surname and first == Names.Self()) then return end
    senderName = Names.Join(first, surname) or senderName

    local mine = ns.db.master.version or 0
    local verdict = Sync.Compare(info, mine)
    if verdict == "newer" then
        heard[channel] = true
        if Sync.IsPlausible(info, mine, ns.Today()) then
            Notify(info, senderName)
        else
            ns.Debug("ignored implausible master v%d from %s", info.version, tostring(senderName))
        end
    elseif verdict == "same" then
        heard[channel] = true
    elseif channel ~= "WHISPER" then
        -- They are behind. Answer after a random delay unless someone else does first.
        heard[channel] = false
        C_Timer.After(2 + math.random() * 6, function()
            if not heard[channel] then Sync.Send(channel, true) end
        end)
    end
end

ns.On("CHAT_MSG_ADDON", function(...)
    local ok, err = pcall(OnAddonMessage, ...)
    if not ok then ns.Debug("sync: %s", tostring(err)) end
end)

ns.On("PLAYER_LOGIN", function()
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
        registered = C_ChatInfo.RegisterAddonMessagePrefix(Sync.PREFIX) ~= false
    end
    -- A newest-known version from an earlier session that we since caught up with.
    local m = ns.db.master
    if m.newest and m.newest.version <= (m.version or 0) then m.newest = nil end
    C_Timer.After(15, function() Sync.Send("GUILD") end)
end)

local wasInGroup = false
ns.On("GROUP_ROSTER_UPDATE", function()
    local inGroup = IsInGroup()
    if inGroup and not wasInGroup then
        C_Timer.After(5, function() Sync.Send(GroupChannel()) end)
    end
    wasInGroup = inGroup
end)

ns.Listen("MASTER_IMPORTED", function() Sync.AnnounceAll(true) end)
