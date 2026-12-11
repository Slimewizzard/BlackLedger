-- Builds the Discord post for "Make suggestion". Plain Lua, unit tested.
--
-- s = {
--   mode = "add" | "remove",
--   entry = { first, surname, severity, category, reason, addedBy, date },
--   story = "what happened" (multi-line),
--   where = "2026-11-27 20:15, Orgrimmar - Valley of Strength",
--   reporter = "First Surname", witnesses = "A B, C D",
--   chat = { "[20:11] [Whisper] Name: text", ... }  (oldest first),
--   proof = "files / links",
--   masterLine = "current master line" (remove mode),
-- }
-- Returns text, droppedChatLines. The text stays under Discord's 2000
-- characters: the oldest chat lines go first, then the story is cut.

local _, ns = ...
ns = ns or {}

local LF = ns.ListFormat
local Names = ns.Names
local SP = {}
ns.SuggestPost = SP

SP.LIMIT = 1950

local function Trim(s)
    return Names.Trim(s or "") or ""
end

-- The date typed at the start of "When / where" ("2026-12-01, Loch Modan"),
-- or nil. Future dates are refused so a typo can't date an entry ahead.
function SP.DateFrom(where, today)
    local y, m, d = Trim(where):match("^(%d%d%d%d)%-(%d%d)%-(%d%d)")
    if not y then return nil end
    m, d = tonumber(m), tonumber(d)
    if m < 1 or m > 12 or d < 1 or d > 31 then return nil end
    local date = ("%s-%02d-%02d"):format(y, m, d)
    if today and date > today then return nil end
    return date
end

-- The place in "When / where", after any leading date and time.
function SP.LocationFrom(where)
    local s = Trim(where)
    s = s:gsub("^%d%d%d%d%-%d%d%-%d%d", "", 1)
    s = s:gsub("^%s*%d%d?:%d%d", "", 1)
    s = s:gsub("^[%s,]+", "")
    return s ~= "" and s or nil
end

-- Keeps pasted text from breaking the post or pinging the whole server.
function SP.Safe(s)
    s = tostring(s or "")
    s = s:gsub("```", "'''")
    s = s:gsub("@(everyone)", "@\226\128\139%1"):gsub("@(here)", "@\226\128\139%1")
    return s
end
local Safe = SP.Safe

local function Quote(text)
    local out = {}
    for line in (text .. "\n"):gmatch("([^\n]*)\n") do
        out[#out + 1] = "> " .. line
    end
    return table.concat(out, "\n")
end

local function Assemble(s, chat, story)
    local e = s.entry
    local name = Safe(Names.Join(e.first, e.surname))
    local out = {}
    local function add(line) out[#out + 1] = line end

    if s.mode == "remove" then
        add("**Black Ledger removal request** — " .. name)
        add("**Why remove:** " .. Safe(Trim(s.reason)))
        add("**Requested by:** " .. Safe(s.reporter or "?"))
    else
        add(("**Black Ledger suggestion** — %s (%s · %s)"):format(name, e.severity:upper(), e.category))
        add("**Reason:** " .. Safe(e.reason))
        if Trim(s.where) ~= "" then add("**When/where:** " .. Safe(Trim(s.where))) end
        local by = "**Reported by:** " .. Safe(s.reporter or "?")
        if Trim(s.witnesses) ~= "" then by = by .. " · **Witnesses:** " .. Safe(Trim(s.witnesses)) end
        add(by)
    end

    if story ~= "" then
        add(s.mode == "remove" and "**Details:**" or "**What happened:**")
        add(Quote(Safe(story)))
    end
    if #chat > 0 then
        add("**Chat:**")
        add("```")
        for _, line in ipairs(chat) do add(Safe(line)) end
        add("```")
    end
    if Trim(s.proof) ~= "" then add("**Proof:** " .. Safe(Trim(s.proof))) end

    if s.mode == "remove" then
        if s.masterLine then
            add("**Line to delete:**")
            add("```")
            add(Safe(s.masterLine))
            add("```")
        end
    else
        add("**Master line:**")
        add("```")
        add(Safe(LF.FormatLine(e)))
        add("```")
    end
    return table.concat(out, "\n")
end

function SP.Build(s)
    local chat = {}
    for i, line in ipairs(s.chat or {}) do chat[i] = line end
    local story = Trim(s.story)
    local dropped = 0

    local text = Assemble(s, chat, story)
    while #text > SP.LIMIT and #chat > 0 do
        table.remove(chat, 1)
        dropped = dropped + 1
        text = Assemble(s, chat, story)
    end
    if #text > SP.LIMIT then
        local keep = #story - (#text - SP.LIMIT) - 3
        if keep < 0 then keep = 0 end
        story = story:sub(1, keep):gsub("[\192-\255][\128-\191]*$", "") .. "\226\128\166"
        text = Assemble(s, chat, story)
    end
    return text, dropped
end
