-- Group invites from flagged players: a card and a chat line. Black Ledger never
-- declines the invite; it only warns.

local _, ns = ...

local Names = ns.Names
local Match = ns.Match

ns.On("PARTY_INVITE_REQUEST", function(name)
    if not ns.db or not ns.db.settings.alertInvite then return end
    local ok, key = pcall(Names.Parse, name)
    if not ok or not key then
        ns.Debug("invite from %s: no surname in the name, can't match", tostring(name))
        return
    end
    local m = Match.ByKey(key)
    if not m or not Match.ShouldAlert(m) then return end
    ns.Print("|cffff5555Group invite from a flagged player:|r %s", Match.Describe(m))
    ns.Card.Show("invite", { { match = m } })
end)
