-- Whispers from flagged players get a coloured [Black Ledger: AVOID] tag. The
-- message itself is never hidden.

local _, ns = ...

local Names = ns.Names
local Match = ns.Match
local Kit = ns.Kit

local function Tag(msg, author)
    if issecretvalue and (issecretvalue(msg) or issecretvalue(author)) then return nil end
    local key = Names.Parse(author)
    local m = key and Match.ByKey(key)
    if not m or not Match.ShouldAlert(m) then return nil end
    return ("|cffb0302f[Black Ledger: |r%s|cffb0302f]|r %s"):format(Kit.Sev(m.entry.severity), msg)
end

local function Filter(_, _, msg, author, ...)
    if not ns.db or not ns.db.settings.alertWhisper then return false end
    local ok, tagged = pcall(Tag, msg, author)
    if ok and tagged then return false, tagged, author, ... end
    return false
end

local add = (ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter) or ChatFrame_AddMessageEventFilter
if add then add("CHAT_MSG_WHISPER", Filter) end
