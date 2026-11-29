-- Lookup: is this player on a list? Personal entries win for display (they
-- are your own note), but both matches are reported.

local _, ns = ...

local Names = ns.Names
local Match = {}
ns.Match = Match

local SEVERITY_RANK = { watch = 1, avoid = 2 }
Match.SEVERITY_RANK = SEVERITY_RANK

-- Returns nil, or { key, entry, personal, master } where entry is the one to show.
function Match.ByKey(key)
    if not key or not ns.db then return nil end
    local personal = ns.db.personal[key]
    local master = ns.db.master.entries[key]
    if not personal and not master then return nil end
    return { key = key, entry = personal or master, personal = personal, master = master }
end

function Match.ByName(first, surname)
    return Match.ByKey(Names.Key(first, surname))
end

function Match.ByUnit(unit)
    return Match.ByKey((Names.KeyFromUnit(unit)))
end

-- Whether a match should raise an alert under the current settings.
function Match.ShouldAlert(m)
    if not m then return false end
    local s = ns.db.settings
    local e = m.entry
    if s.mutedCategories[e.category] then return false end
    return (SEVERITY_RANK[e.severity] or 0) >= (SEVERITY_RANK[s.minSeverity] or 1)
end

-- Called after every change to the lists; windows and alerts listen.
function Match.Rebuild()
    ns.Fire("LISTS_CHANGED")
end

local function Count(t)
    local n = 0
    for _ in pairs(t) do n = n + 1 end
    return n
end

function Match.ListStatus()
    local db = ns.db
    local master = db.master.version > 0
        and ("Master v%d (%s): %s"):format(db.master.version, db.master.date or "?", ns.Plural(Count(db.master.entries), "player"))
        or "Master: not imported yet"
    if db.master.newest and db.master.newest.version > db.master.version then
        master = master .. (" |cffffd100(v%d available)|r"):format(db.master.newest.version)
    end
    return master .. "   ·   Personal: " .. ns.Plural(Count(db.personal), "player")
end

local SEVERITY_COLOR = { watch = "ffd100", avoid = "ff3030" }
Match.SEVERITY_COLOR = SEVERITY_COLOR

function Match.Describe(m)
    local e = m.entry
    local source = (m.personal and m.master) and "master+personal" or (m.personal and "personal" or "master")
    return ("|cff%s%s|r %s — %s: %s |cff888888(%s)|r"):format(
        SEVERITY_COLOR[e.severity] or "ffffff", e.severity:upper(),
        Names.Join(e.first, e.surname), e.category, e.reason, source)
end

function ns.Slash.check(rest)
    local key, first, surname = Names.Parse(rest)
    if not key then
        ns.Print("usage: /blackledger check First Surname")
        return
    end
    local m = Match.ByKey(key)
    if m then
        ns.Print(Match.Describe(m))
    else
        ns.Print("%s is not on any list.", Names.Join(first, surname))
    end
end

function ns.Slash.status()
    local db = ns.db
    local mc, pc = 0, 0
    for _ in pairs(db.master.entries) do mc = mc + 1 end
    for _ in pairs(db.personal) do pc = pc + 1 end
    if db.master.version > 0 then
        ns.Print("master v%d (%s): %s", db.master.version, db.master.date or "?", ns.Plural(mc, "player"))
    else
        ns.Print("master: not imported yet")
    end
    local newest = db.master.newest
    if newest and newest.version > db.master.version then
        ns.Print("|cffffd100master v%d is out|r (reported by %s) — get it from %s", newest.version, newest.from or "someone", ns.LINKS.master)
    end
    ns.Print("personal: %s", ns.Plural(pc, "player"))
end
