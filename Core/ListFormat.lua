-- The plain-text list format shared by the master list (GitHub) and personal
-- exports. Plain Lua, no WoW API, tested outside the game.
--
--   #BLACKLEDGER-MASTER v12 2026-11-27
--   # comment
--   First Surname ; severity ; category ; added by ; date ; reason
--
--   #BLACKLEDGER-PERSONAL 2026-11-27 Slime Wizzard
--   ...same entry lines...
--
-- Fields are separated by ";". The reason is last and may itself contain ";".
-- Blank lines, "#" comments and Discord code fences (```) are ignored.

local _, ns = ...
ns = ns or {}

local Names = ns.Names
local LF = {}
ns.ListFormat = LF

LF.SEVERITIES = { "watch", "avoid" }
LF.CATEGORIES = { "scam", "grief", "ninja", "toxic", "other" }
LF.MAX_REASON = 120

local function Set(list)
    local s = {}
    for _, v in ipairs(list) do s[v] = true end
    return s
end
local SEVERITY_SET = Set(LF.SEVERITIES)
local CATEGORY_SET = Set(LF.CATEGORIES)

local Trim = Names.Trim

local function IsDate(s)
    return type(s) == "string" and s:match("^%d%d%d%d%-%d%d%-%d%d$") ~= nil
end
LF.IsDate = IsDate

-- Text from a WoW edit box comes back with every "|" doubled.
function LF.UnescapeEditBox(text)
    return (text:gsub("||", "|"))
end

function LF.EscapeEditBox(text)
    return (text:gsub("|", "||"))
end

-- Strips characters that would break a line: the separator (except in the
-- reason) and line breaks.
local function Clean(s, allowSeparator)
    s = Trim(tostring(s or "")) or ""
    s = s:gsub("[\r\n\t]+", " ")
    if not allowSeparator then s = s:gsub(";", ",") end
    return s
end

-- Checks a finished entry table. Returns entry (normalized) or nil, reason.
function LF.ValidateEntry(e)
    if type(e) ~= "table" then return nil, "not an entry" end
    local first, surname = Names.Normalize(e.first, e.surname)
    if not first then return nil, "missing name" end
    if not surname then return nil, "missing surname (first name alone is ambiguous)" end

    local severity = (Trim(e.severity) or ""):lower()
    if not SEVERITY_SET[severity] then
        return nil, "unknown severity '" .. tostring(e.severity) .. "' (use " .. table.concat(LF.SEVERITIES, "/") .. ")"
    end
    local category = (Trim(e.category) or ""):lower()
    if not CATEGORY_SET[category] then
        return nil, "unknown category '" .. tostring(e.category) .. "' (use " .. table.concat(LF.CATEGORIES, "/") .. ")"
    end
    local addedBy = Clean(e.addedBy)
    if addedBy == "" then return nil, "missing 'added by'" end
    local date = Trim(e.date) or ""
    if not IsDate(date) then return nil, "bad date '" .. date .. "' (use YYYY-MM-DD)" end
    local reason = Clean(e.reason, true)
    if reason == "" then return nil, "missing reason" end
    if #reason > LF.MAX_REASON then
        return nil, "reason longer than " .. LF.MAX_REASON .. " characters"
    end

    return {
        first = Clean(first), surname = Clean(surname),
        severity = severity, category = category,
        addedBy = addedBy, date = date, reason = reason,
    }
end

function LF.Key(e)
    return Names.Key(e.first, e.surname)
end

-- Splits "a ; b ; c ; d ; e ; reason; with; semicolons" into 6 fields.
local function SplitLine(line)
    local fields = {}
    local pos = 1
    for _ = 1, 5 do
        local s = line:find(";", pos, true)
        if not s then return nil end
        fields[#fields + 1] = line:sub(pos, s - 1)
        pos = s + 1
    end
    fields[6] = line:sub(pos)
    return fields
end

function LF.ParseLine(line)
    local f = SplitLine(line)
    if not f then return nil, "expected 6 fields: name ; severity ; category ; added by ; date ; reason" end
    local first, surname = Names.Normalize(f[1])
    return LF.ValidateEntry({
        first = first, surname = surname,
        severity = f[2], category = f[3], addedBy = f[4], date = f[5], reason = f[6],
    })
end

function LF.FormatLine(e)
    return table.concat({
        Names.Join(e.first, e.surname), e.severity, e.category, e.addedBy, e.date, e.reason,
    }, " ; ")
end

-- Parses a whole pasted list.
-- Returns result or nil, error. result = {
--   kind = "MASTER" | "PERSONAL",
--   version = n (master), date = "YYYY-MM-DD", exporter = "..." (personal),
--   entries = { [key] = entry }, count = n,
--   rejected = { { line = n, text = "...", reason = "..." } },
-- }
function LF.Parse(text, fromEditBox)
    if type(text) ~= "string" then return nil, "nothing to import" end
    if fromEditBox then text = LF.UnescapeEditBox(text) end
    text = text:gsub("\r\n?", "\n")

    local result = { entries = {}, count = 0, rejected = {} }
    local seenAt = {}
    local n = 0

    for raw in (text .. "\n"):gmatch("([^\n]*)\n") do
        n = n + 1
        local line = Trim(raw)
        if line == "" or line:find("^```") then
            -- skip
        elseif not result.kind then
            local kind, rest = line:match("^#BLACKLEDGER%-(%u+)%s*(.-)$")
            if kind == "MASTER" then
                local v, d = rest:match("^v(%d+)%s+(%S+)")
                if not v or not IsDate(d) then
                    return nil, "line " .. n .. ": master header must be '#BLACKLEDGER-MASTER v<number> YYYY-MM-DD'"
                end
                result.kind, result.version, result.date = kind, tonumber(v), d
            elseif kind == "PERSONAL" then
                local d, who = rest:match("^(%S+)%s*(.-)$")
                if not IsDate(d) then
                    return nil, "line " .. n .. ": personal header must be '#BLACKLEDGER-PERSONAL YYYY-MM-DD <name>'"
                end
                result.kind, result.date, result.exporter = kind, d, who ~= "" and who or nil
            elseif line:sub(1, 1) == "#" then
                -- comment before the header
            else
                return nil, "missing '#BLACKLEDGER-MASTER' or '#BLACKLEDGER-PERSONAL' header line"
            end
        elseif line:sub(1, 1) == "#" then
            -- comment
        else
            local entry, err = LF.ParseLine(line)
            if entry then
                local key = LF.Key(entry)
                if seenAt[key] then
                    err = "duplicate of line " .. seenAt[key]
                    entry = nil
                else
                    seenAt[key] = n
                    result.entries[key] = entry
                    result.count = result.count + 1
                end
            end
            if not entry then
                result.rejected[#result.rejected + 1] = { line = n, text = line, reason = err }
            end
        end
    end

    if not result.kind then return nil, "missing '#BLACKLEDGER-MASTER' or '#BLACKLEDGER-PERSONAL' header line" end
    return result
end

local function SortedKeys(t)
    local keys = {}
    for k in pairs(t) do keys[#keys + 1] = k end
    table.sort(keys)
    return keys
end
LF.SortedKeys = SortedKeys

-- header: { kind = "MASTER", version = n, date = d } or
--         { kind = "PERSONAL", date = d, exporter = "..." }
function LF.Serialize(header, entries)
    local out = {}
    if header.kind == "MASTER" then
        out[1] = ("#BLACKLEDGER-MASTER v%d %s"):format(header.version, header.date)
    else
        out[1] = ("#BLACKLEDGER-PERSONAL %s %s"):format(header.date, header.exporter or ""):gsub("%s+$", "")
    end
    out[#out + 1] = "# Name ; severity ; category ; added by ; date ; reason"
    for _, key in ipairs(SortedKeys(entries)) do
        out[#out + 1] = LF.FormatLine(entries[key])
    end
    return table.concat(out, "\n") .. "\n"
end

local FIELDS = { "first", "surname", "severity", "category", "addedBy", "date", "reason" }

function LF.SameEntry(a, b)
    for _, f in ipairs(FIELDS) do
        if a[f] ~= b[f] then return false end
    end
    return true
end

-- What an import would change. Returns { added = {keys}, removed = {keys}, changed = {keys} }.
function LF.Diff(old, new)
    old = old or {}
    local d = { added = {}, removed = {}, changed = {} }
    for _, k in ipairs(SortedKeys(new)) do
        if not old[k] then
            d.added[#d.added + 1] = k
        elseif not LF.SameEntry(old[k], new[k]) then
            d.changed[#d.changed + 1] = k
        end
    end
    for _, k in ipairs(SortedKeys(old)) do
        if not new[k] then d.removed[#d.removed + 1] = k end
    end
    return d
end
