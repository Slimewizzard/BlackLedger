-- The chat evidence buffer for suggestions: the last N lines each player
-- sent near you (say, party, whispers, ...), plus loot/roll lines of group
-- members and trades. In memory only, unless "keep across reload" is on
-- (then saved for 24 hours). The top half is plain Lua (tested); the event
-- handling below only runs in the game.

local _, ns = ...
ns = ns or {}

local Names = ns.Names
local Evidence = {}
ns.Evidence = Evidence

Evidence.KEEP_SECONDS = 24 * 60 * 60

-- Strips colours, links, textures and raid icons down to plain text.
function Evidence.Clean(text)
    text = tostring(text or "")
    text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    text = text:gsub("|H.-|h(.-)|h", "%1")
    text = text:gsub("|T.-|t", ""):gsub("|A.-|a", "")
    text = text:gsub("{[rR][tT]%d}", ""):gsub("||", "|")
    text = text:gsub("`", "'")
    return (text:gsub("%s+", " "):gsub("^ ", ""):gsub(" $", ""))
end

-- item = { t = time, clock = "20:11", kind = "Whisper", text = "...", you = true|nil }
function Evidence.Push(store, key, item, max)
    local list = store[key]
    if not list then
        list = {}
        store[key] = list
    end
    list[#list + 1] = item
    while #list > max do table.remove(list, 1) end
end

function Evidence.Prune(store, now, keepSeconds)
    for key, list in pairs(store) do
        local i = 1
        while list[i] and now - list[i].t > keepSeconds do i = i + 1 end
        if i > 1 then
            for _ = 1, i - 1 do table.remove(list, 1) end
        end
        if #list == 0 then store[key] = nil end
    end
end

-- "[20:11] [Whisper] Rica Linwood: text" ("You -> Rica Linwood" for your own whispers).
function Evidence.Format(item, name)
    if item.you then
        return ("[%s] [%s] You -> %s: %s"):format(item.clock, item.kind, name, item.text)
    end
    if item.kind == "Loot" or item.kind == "System" or item.kind == "Trade" or item.kind == "Emote" then
        return ("[%s] [%s] %s"):format(item.clock, item.kind, item.text)
    end
    return ("[%s] [%s] %s: %s"):format(item.clock, item.kind, name, item.text)
end

if not ns.On then return end -- outside the game (tests) stop here

--------------------------------------------------------------------------
-- In game
--------------------------------------------------------------------------

local session = {}

local function Settings() return ns.db.settings end

local function Store()
    if Settings().evidenceKeep then
        ns.db.evidence = ns.db.evidence or {}
        return ns.db.evidence
    end
    return session
end

function Evidence.For(key)
    return Store()[key] or {}
end

function Evidence.Count()
    local n = 0
    for _, list in pairs(Store()) do n = n + #list end
    return n
end

function Evidence.Clear()
    wipe(session)
    ns.db.evidence = nil
end

-- Called when "keep across reload" is switched.
function Evidence.SetKeep(on)
    Settings().evidenceKeep = on
    if on then
        ns.db.evidence = ns.db.evidence or {}
        for key, list in pairs(session) do ns.db.evidence[key] = list end
        wipe(session)
    else
        for key, list in pairs(ns.db.evidence or {}) do session[key] = list end
        ns.db.evidence = nil
    end
end

local function IsSecret(v)
    return issecretvalue and issecretvalue(v)
end

local selfKey
local function SelfKey()
    selfKey = selfKey or Names.Key(Names.Self())
    return selfKey
end

local function Record(key, kind, text, you)
    if not key then return end
    Evidence.Push(Store(), key, {
        t = time(), clock = date("%H:%M"), kind = kind, text = Evidence.Clean(text), you = you,
    }, math.max(5, Settings().evidenceLines or 30))
end

-- event -> { label, settings type }
local CHAT = {
    CHAT_MSG_SAY = { "Say", "say" },
    CHAT_MSG_YELL = { "Yell", "say" },
    CHAT_MSG_PARTY = { "Party", "party" },
    CHAT_MSG_PARTY_LEADER = { "Party", "party" },
    CHAT_MSG_RAID = { "Raid", "party" },
    CHAT_MSG_RAID_LEADER = { "Raid", "party" },
    CHAT_MSG_RAID_WARNING = { "Raid", "party" },
    CHAT_MSG_INSTANCE_CHAT = { "Instance", "party" },
    CHAT_MSG_INSTANCE_CHAT_LEADER = { "Instance", "party" },
    CHAT_MSG_WHISPER = { "Whisper", "whisper" },
    CHAT_MSG_WHISPER_INFORM = { "Whisper", "whisper", true },
    CHAT_MSG_GUILD = { "Guild", "guild" },
    CHAT_MSG_OFFICER = { "Guild", "guild" },
    CHAT_MSG_EMOTE = { "Emote", "emote" },
    CHAT_MSG_TEXT_EMOTE = { "Emote", "emote" },
    CHAT_MSG_CHANNEL = { "Channel", "channel" },
}

local function OnChat(event, msg, author)
    local s = Settings()
    local spec = CHAT[event]
    if not s.evidence or not s.evidenceTypes[spec[2]] then return end
    if IsSecret(msg) or IsSecret(author) then return end

    local key = Names.Parse(author)
    if not key then return end
    local you = spec[3]
    if not you and key == SelfKey() then return end

    local text = msg
    if event == "CHAT_MSG_EMOTE" then text = Names.Join(Names.Normalize(author)) .. " " .. msg end
    Record(key, spec[1], text, you)
end

for event in pairs(CHAT) do
    ns.On(event, function(...)
        local ok, err = pcall(OnChat, event, ...)
        if not ok then ns.Debug("evidence %s: %s", event, tostring(err)) end
    end)
end

-- Loot and roll lines start with the player's name: "Rica Linwood receives loot: ...",
-- "Rica Linwood rolls 45 (1-100)". Only kept for current group members.
local function OnSystemLine(kind, msg)
    local s = Settings()
    if not s.evidence or not s.evidenceTypes.loot or IsSecret(msg) then return end
    local clean = Evidence.Clean(msg)
    local first, surname = clean:match("^(%S+) (%S+)")
    local key = first and Names.Key(first, surname)
    if not key or key == SelfKey() then return end
    if not (ns.Group and ns.Group.Members()[key]) then return end
    Record(key, kind, clean)
end

ns.On("CHAT_MSG_LOOT", function(msg) pcall(OnSystemLine, "Loot", msg) end)
ns.On("CHAT_MSG_SYSTEM", function(msg) pcall(OnSystemLine, "System", msg) end)

-- Trades: who, and what both sides had in the window when both accepted.
local function Money(copper)
    copper = tonumber(copper) or 0
    local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    local parts = {}
    if g > 0 then parts[#parts + 1] = g .. "g" end
    if s > 0 then parts[#parts + 1] = s .. "s" end
    if c > 0 or #parts == 0 then parts[#parts + 1] = c .. "c" end
    return table.concat(parts, " ")
end
Evidence.Money = Money

local tradeKey, tradeName

local function TradeSide(getItem, money)
    local parts = {}
    if money and money > 0 then parts[#parts + 1] = Money(money) end
    for i = 1, 6 do
        local name, _, count = getItem(i)
        if name then parts[#parts + 1] = (count and count > 1) and (name .. " x" .. count) or name end
    end
    return #parts > 0 and table.concat(parts, ", ") or "nothing"
end

ns.On("TRADE_SHOW", function()
    local s = Settings()
    if not s.evidence or not s.evidenceTypes.trade then tradeKey = nil return end
    local first, surname = Names.FromUnit("NPC")
    tradeKey = Names.Key(first, surname)
    tradeName = Names.Join(first, surname)
    if tradeKey then Record(tradeKey, "Trade", "Trade window opened with " .. tradeName) end
end)

ns.On("TRADE_ACCEPT_UPDATE", function(playerAccepted, targetAccepted)
    if not tradeKey or playerAccepted ~= 1 or targetAccepted ~= 1 then return end
    pcall(function()
        Record(tradeKey, "Trade", ("Both accepted. You gave: %s. %s gave: %s."):format(
            TradeSide(GetTradePlayerItemInfo, GetPlayerTradeMoney()), tradeName,
            TradeSide(GetTradeTargetItemInfo, GetTargetTradeMoney())))
    end)
end)

ns.On("PLAYER_LOGIN", function()
    if ns.db.evidence then Evidence.Prune(ns.db.evidence, time(), Evidence.KEEP_SECONDS) end
end)
