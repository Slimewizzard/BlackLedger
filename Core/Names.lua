-- Player identity on WoW Forever: one superrealm, every player has a first
-- name and a surname, no realm part.
--
-- The client hands names over in different shapes:
--   UnitName(other)      -> "First", "Surname"
--   UnitName("player")   -> "First Surname"        (joined)
--   chat sender / invite -> "First Surname"        (joined)
--   cross-realm style    -> "First-Realm"          (not seen on Forever, shed anyway)
-- Normalize() turns all of them into first, surname. Matching uses Key():
-- the lowercased "first surname". A surname is required for a key, because
-- first names are not unique on a superrealm.
--
-- Everything above FromUnit is plain Lua so tests can run it outside the game.

local _, ns = ...
ns = ns or {}

local Names = {}
ns.Names = Names

function Names.Trim(s)
    if type(s) ~= "string" then return nil end
    return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function Collapse(s)
    return (s:gsub("%s+", " "))
end

-- Returns first, surname (surname may be nil), or nil when there is no name.
function Names.Normalize(a, b)
    local first = Names.Trim(a)
    local surname = Names.Trim(b)

    if not first or first == "" then return nil end
    if first == (UNKNOWNOBJECT or "Unknown") or first == (UNKNOWN or "Unknown") then
        return nil
    end
    first = Collapse(first)

    -- A "Name-Realm" suffix cannot be part of a WoW name.
    local head = first:match("^([^%-]+)%-")
    if head then first = Names.Trim(head) end

    if surname == "" then surname = nil end

    if not surname then
        local part, rest = first:match("^(%S+)%s+(.+)$")
        if part then first, surname = part, rest end
    end

    if surname then surname = Collapse(surname) end
    return first, surname
end

function Names.Join(first, surname)
    if not first then return nil end
    if surname and surname ~= "" then return first .. " " .. surname end
    return first
end

-- The lookup key, or nil when the name has no surname.
function Names.Key(first, surname)
    first, surname = Names.Normalize(first, surname)
    if not first or not surname then return nil end
    return (first .. " " .. surname):lower()
end

-- Parses a single "First Surname" string into its key and display parts.
function Names.Parse(full)
    local first, surname = Names.Normalize(full)
    if not first or not surname then return nil end
    return (first .. " " .. surname):lower(), first, surname
end

--------------------------------------------------------------------------
-- In-game readers (WoW API)
--------------------------------------------------------------------------

function Names.FromUnit(unit)
    if not unit or not UnitExists or not UnitExists(unit) or not UnitIsPlayer(unit) then
        return nil
    end
    local first, surname = Names.Normalize(UnitName(unit))
    if first and surname then return first, surname end
    if UnitFullName then
        local f2, s2 = Names.Normalize(UnitFullName(unit))
        if f2 then return f2, s2 end
    end
    return first, surname
end

function Names.KeyFromUnit(unit)
    local first, surname = Names.FromUnit(unit)
    return Names.Key(first, surname), first, surname
end

function Names.Self()
    return Names.FromUnit("player")
end
