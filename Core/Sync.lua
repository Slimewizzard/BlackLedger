-- Master list sync between Black Ledger users.
--
-- Version announcements ("V:13:2026-12-01:143" = version, date, player
-- count) go to guild and group, so everyone hears when a newer list is out:
--
--   login            -> announce to guild
--   joining a group  -> announce to party / raid / instance
--   master imported  -> announce to guild and group
--   hear an older version -> one of the newer users answers (random delay,
--                            skipped if someone else answered first)
--
-- The list itself only travels from a curator, and never spreads further:
--
--   each player picks ONE curator (Settings > Curator)
--   curator announces a newer version on GUILD -> "R:13:curator key" on GUILD
--   curator's addon sends the list once on GUILD as chunks "L:13:i:n:text"
--   everyone whose curator that is and who is behind takes it, then is asked
--   whether to import (UI/ImportExport.lua). Nothing imports by itself.
--
-- Lists are only accepted over GUILD and only from your own curator: the
-- server sets the sender, so nobody else can send one, and a list can't
-- leave the guild. Members never pass a list on.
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
Sync.CHUNK = 200          -- list bytes per message, under the 255 limit with the "L:" header
Sync.MAX_CHUNKS = 150     -- about 30 KB, a few hundred players
Sync.RESEND_WAIT = 120    -- a curator sends the same version at most this often
Sync.REQUEST_WAIT = 30    -- no list by then: fall back to the GitHub link
Sync.TRANSFER_WAIT = 240  -- an unfinished transfer is dropped after this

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

function Sync.EncodeRequest(version, curatorKey)
    return ("R:%d:%s"):format(version, curatorKey)
end

function Sync.DecodeRequest(msg)
    local v, key = msg:match("^R:(%d+):(.+)$")
    if v then return tonumber(v), key end
end

-- Newlines aren't safe in addon messages; serialized list lines never hold tabs.
function Sync.Chunks(version, text)
    text = text:gsub("\n", "\t")
    local out = {}
    local n = math.ceil(#text / Sync.CHUNK)
    for i = 1, n do
        out[i] = ("L:%d:%d:%d:%s"):format(version, i, n, text:sub((i - 1) * Sync.CHUNK + 1, i * Sync.CHUNK))
    end
    return out
end

function Sync.DecodeChunk(msg)
    local v, i, n, data = msg:match("^L:(%d+):(%d+):(%d+):(.*)$")
    if not v then return nil end
    return tonumber(v), tonumber(i), tonumber(n), data
end

function Sync.Join(parts, n)
    return (table.concat(parts, "", 1, n):gsub("\t", "\n"))
end

if not ns.On then return end -- outside the game (tests) stop here

--------------------------------------------------------------------------
-- In game
--------------------------------------------------------------------------

local Names = ns.Names
local LF = ns.ListFormat

local lastSent, heard, notified = {}, {}, {}
local registered = false
local requested, seen, received, sentAt = {}, {}, {}, {}
local incoming, lastPartAt, askedAt, toldUpToDate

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

local function SelfKey()
    return Names.Key(Names.Self())
end

-- Older clients return true/false, newer ones a result code (0 = sent).
local function Sent(result)
    return result == nil or result == true or result == 0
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

-- One message at a time; the server throttles bursts, so a refused one is retried.
local function SendPaced(channel, msgs)
    local i, failures = 1, 0
    local function Step()
        if i > #msgs then return end
        local result = C_ChatInfo.SendAddonMessage(Sync.PREFIX, msgs[i], channel)
        if Sent(result) then
            i, failures = i + 1, 0
            C_Timer.After(0.3, Step)
        else
            ns.Debug("message %d/%d refused (%s), retrying", i, #msgs, tostring(result))
            failures = failures + 1
            if failures > 10 then
                ns.Debug("gave up sending the master list on %s", channel)
                return
            end
            C_Timer.After(1.5, Step)
        end
    end
    Step()
end

--------------------------------------------------------------------------
-- Curator
--------------------------------------------------------------------------

-- Returns key, display name (both nil when none is set).
function Sync.Curator()
    local name = ns.db and ns.db.settings.curator
    if not name then return nil end
    return Names.Key(name), name
end

-- name nil clears. Returns the stored name, or nil, error.
function Sync.SetCurator(name)
    if not name then
        ns.db.settings.curator = nil
        ns.Fire("CURATOR_CHANGED")
        return nil
    end
    local key, first, surname = Names.Parse(name)
    if not key then return nil, "use First Surname" end
    if key == SelfKey() then return nil, "you can't be your own curator" end
    ns.db.settings.curator = Names.Join(first, surname)
    ns.Fire("CURATOR_CHANGED")
    -- Otherwise nothing happens until their next announcement.
    C_Timer.After(1, function()
        local ok, err = Sync.AskCurator()
        if not ok then ns.Print(err) end
    end)
    return ns.db.settings.curator
end

-- Asks your curator for their list now. Version 0 means "whatever you have";
-- their addon still sends at most once per RESEND_WAIT.
-- Returns the curator's name, or nil, a reason to show.
function Sync.AskCurator()
    local key, name = Sync.Curator()
    if not key then return nil, "No curator set." end
    if not Enabled() or not registered then
        return nil, "Turn on version sharing first (Settings > Lists & data > New versions)."
    end
    if not IsInGuild() or Sync.InGuild(key) == false then return nil, name .. " is not in your guild." end
    local now = GetTime()
    if askedAt and now - askedAt < 10 then return nil, "Already asked, give it a moment." end
    askedAt, toldUpToDate = now, false
    wipe(received) -- a list you said "Not now" to can be offered again
    C_ChatInfo.SendAddonMessage(Sync.PREFIX, Sync.EncodeRequest(0, key), "GUILD")
    ns.Print("Asked your curator %s for their master list…", name)
    C_Timer.After(Sync.REQUEST_WAIT, function()
        if not lastPartAt or lastPartAt < now then
            ns.Print("No answer from %s. They may be offline or on an older Black Ledger, or they sent their list in the last two minutes (try again later).", name)
        end
    end)
    return name
end

-- true / false, or nil while the guild roster hasn't loaded.
function Sync.InGuild(key)
    if not key or not IsInGuild() then return false end
    local total = GetNumGuildMembers and GetNumGuildMembers() or 0
    if total == 0 then return nil end
    for i = 1, total do
        local name = GetGuildRosterInfo(i)
        if name and Names.Key(name) == key then return true end
    end
    return false
end

--------------------------------------------------------------------------
-- Receiving
--------------------------------------------------------------------------

local function Remember(info, sender)
    local newest = ns.db.master.newest
    if not newest or info.version > newest.version then
        ns.db.master.newest = { version = info.version, date = info.date, from = sender, seen = time() }
        ns.Match.Rebuild()
    end
end

local function Notify(info, sender)
    Remember(info, sender)
    if notified[info.version] then return end
    notified[info.version] = true
    local mine = ns.db.master.version or 0
    ns.Print("|cffffd100Master list v%d%s is out|r (you have %s), reported by %s. %s",
        info.version, info.date and (" (" .. info.date .. ")") or "",
        mine > 0 and ("v" .. mine) or "none", sender or "someone", ns.LATEST_LINK)
end

-- Whoever reported it, the list itself is only asked from your curator.
local function FromCurator(info, sender)
    Remember(info, sender)
    local now = GetTime()
    if requested[info.version] and now - requested[info.version] < Sync.RESEND_WAIT then return end
    requested[info.version] = now
    local curatorKey, curatorName = Sync.Curator()
    if Names.Key(sender) == curatorKey then
        ns.Print("Your curator %s has master list v%d. Fetching it…", curatorName, info.version)
    else
        ns.Print("Master list v%d is out (reported by %s). Asking your curator %s for it…", info.version, sender or "someone", curatorName)
    end
    C_ChatInfo.SendAddonMessage(Sync.PREFIX, Sync.EncodeRequest(info.version, curatorKey), "GUILD")
    -- An older addon or sharing switched off on their side: nothing comes.
    C_Timer.After(Sync.REQUEST_WAIT, function()
        if not seen[info.version] and (ns.db.master.version or 0) < info.version then Notify(info, sender) end
    end)
end

local function OnVersion(info, channel, senderKey, senderName)
    local mine = ns.db.master.version or 0
    local verdict = Sync.Compare(info, mine)
    if verdict == "newer" then
        heard[channel] = true
        local curatorKey = Sync.Curator()
        if not Sync.IsPlausible(info, mine, ns.Today()) then
            ns.Debug("ignored implausible master v%d from %s", info.version, tostring(senderName))
        elseif channel == "GUILD" and curatorKey and Sync.InGuild(curatorKey) ~= false then
            FromCurator(info, senderName)
        else
            Notify(info, senderName)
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

local function OnChunk(msg, channel, senderKey, senderName)
    if channel ~= "GUILD" then return ns.Debug("list part ignored: came on %s, not GUILD", tostring(channel)) end
    local curatorKey = Sync.Curator()
    if not senderKey or senderKey ~= curatorKey then
        return ns.Debug("list part ignored: sender %s (key %s) is not your curator (%s)",
            tostring(senderName), tostring(senderKey), tostring(curatorKey))
    end
    lastPartAt = GetTime()
    local version, i, n, data = Sync.DecodeChunk(msg)
    if not version or n < 1 or n > Sync.MAX_CHUNKS or i < 1 or i > n then return ns.Debug("list part ignored: malformed") end
    if version <= (ns.db.master.version or 0) or received[version] then
        if askedAt and not toldUpToDate and version <= (ns.db.master.version or 0) then
            toldUpToDate = true
            ns.Print("You already have your curator's latest master list (v%d).", version)
        end
        return ns.Debug("list part ignored: v%d is not newer than yours, or already offered", version)
    end
    seen[version] = true
    ns.Debug("list part %d/%d of v%d from %s", i, n, version, senderName)

    local now = GetTime()
    if not incoming or incoming.version ~= version or incoming.n ~= n or now - incoming.started > Sync.TRANSFER_WAIT then
        incoming = { version = version, n = n, parts = {}, got = 0, started = now }
    end
    if not incoming.parts[i] then
        incoming.parts[i] = data
        incoming.got = incoming.got + 1
    end
    if incoming.got < n then return end

    local text = Sync.Join(incoming.parts, n)
    incoming = nil
    received[version] = true
    ns.Fire("CURATOR_LIST", text, senderName, version)
end

--------------------------------------------------------------------------
-- Being a curator
--------------------------------------------------------------------------

local function OnRequest(msg, channel)
    if channel ~= "GUILD" or not ns.db.settings.shareMaster then return end
    local version, key = Sync.DecodeRequest(msg)
    if not version or key ~= SelfKey() then return end
    local m = ns.db.master
    if m.version == 0 or version > m.version then return end
    local now = GetTime()
    if sentAt[m.version] and now - sentAt[m.version] < Sync.RESEND_WAIT then return end
    sentAt[m.version] = now
    -- Wait a moment so everyone asking at once gets the same single send.
    C_Timer.After(2, function()
        local cur = ns.db.master
        if cur.version == 0 then return end
        local text = LF.Serialize({ kind = "MASTER", version = cur.version, date = cur.date or ns.Today() }, cur.entries)
        local msgs = Sync.Chunks(cur.version, text)
        if #msgs > Sync.MAX_CHUNKS then
            ns.Debug("master list too large to send in game (%d messages)", #msgs)
            return
        end
        ns.Debug("sending master v%d to the guild (%d messages)", cur.version, #msgs)
        SendPaced("GUILD", msgs)
    end)
end

--------------------------------------------------------------------------
-- Events
--------------------------------------------------------------------------

local function OnAddonMessage(prefix, msg, channel, sender)
    if prefix ~= Sync.PREFIX or not Enabled() or type(msg) ~= "string" then return end

    local senderName = sender and (Ambiguate and Ambiguate(sender, "none") or sender)
    local first, surname = Names.Normalize(senderName)
    if Names.Key(first, surname) == SelfKey() or (first and not surname and first == Names.Self()) then return end
    local senderKey = Names.Key(first, surname)
    -- Raw sender shown so a name format surprise is visible in /blackledger debug.
    ns.Debug("%s from '%s' on %s", msg:sub(1, 2), tostring(sender), tostring(channel))
    senderName = Names.Join(first, surname) or senderName

    local kind = msg:sub(1, 2)
    if kind == "V:" then
        local info = Sync.Decode(msg)
        if info then OnVersion(info, channel, senderKey, senderName) end
    elseif kind == "R:" then
        OnRequest(msg, channel)
    elseif kind == "L:" then
        OnChunk(msg, channel, senderKey, senderName)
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
    -- The curator check needs the roster.
    if C_GuildInfo and C_GuildInfo.GuildRoster then C_GuildInfo.GuildRoster() end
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

--------------------------------------------------------------------------
-- /blackledger curator [First Surname | clear]
--------------------------------------------------------------------------

local function GuildNote(key)
    local inGuild = Sync.InGuild(key)
    if inGuild == false then return " |cffff5555(not in your guild: their lists won't reach you)|r" end
    return ""
end

function ns.Slash.curator(rest)
    rest = Names.Trim(rest or "") or ""
    if rest == "" then
        local key, name = Sync.Curator()
        if name then
            ns.Print("Your curator: %s%s", name, GuildNote(key))
        else
            ns.Print("No curator set. Use /blackledger curator First Surname")
        end
    elseif rest:lower() == "clear" then
        Sync.SetCurator(nil)
        ns.Print("Curator cleared. Master lists only come from GitHub now.")
    else
        local name, err = Sync.SetCurator(rest)
        if not name then
            ns.Print("|cffff5555%s|r", err)
            return
        end
        ns.Print("Your curator is now %s.%s", name, GuildNote((Sync.Curator())))
    end
end
