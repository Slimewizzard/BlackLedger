-- The personal list: the only list the user writes to directly.

local _, ns = ...

local Names = ns.Names
local LF = ns.ListFormat
local Personal = {}
ns.Personal = Personal

-- Adds or replaces an entry. Returns key, entry, replaced or nil, error.
function Personal.Set(entry)
    local e, err = LF.ValidateEntry(entry)
    if not e then return nil, err end
    local key = LF.Key(e)
    local replaced = ns.db.personal[key] ~= nil
    ns.db.personal[key] = e
    if ns.Group then ns.Group.MarkSeen(key) end
    ns.Match.Rebuild()
    return key, e, replaced
end

function Personal.Remove(key)
    local e = ns.db.personal[key]
    if not e then return nil end
    ns.db.personal[key] = nil
    ns.Match.Rebuild()
    return e
end

-- /blackledger add First Surname ; severity ; category ; reason
-- or a full list line (with added by + date), e.g. from examples/test-personal.txt.
function ns.Slash.add(rest)
    rest = LF.UnescapeEditBox(rest or "")
    local parts = 0
    for _ in rest:gmatch(";") do parts = parts + 1 end

    local entry, err
    if parts >= 5 then
        entry, err = LF.ParseLine(rest, parts == 5 and 1 or 2)
    elseif parts == 3 then
        local name, sev, cat, reason = rest:match("^(.-);(.-);(.-);(.*)$")
        local first, surname = Names.Normalize(name)
        entry = {
            first = first, surname = surname, severity = sev, category = cat, reason = reason,
            addedBy = Names.Join(Names.Self()) or "?", date = ns.Today(),
        }
    else
        err = "usage: /blackledger add First Surname ; watch|avoid ; scam|grief|ninja|toxic|other ; reason"
    end

    local key, e, replaced
    if entry then key, e, replaced = Personal.Set(entry) end
    if not key then
        ns.Print("|cffff5555%s|r", e or err or "could not add")
        return
    end
    ns.Print("%s %s on your personal list.", Names.Join(e.first, e.surname), replaced and "updated" or "added")
end

-- /blackledger remove First Surname
function ns.Slash.remove(rest)
    local key, first, surname = Names.Parse(rest)
    if not key then
        ns.Print("usage: /blackledger remove First Surname")
        return
    end
    if Personal.Remove(key) then
        ns.Print("%s removed from your personal list.", Names.Join(first, surname))
    else
        ns.Print("%s is not on your personal list.", Names.Join(first, surname))
    end
end
