-- Optional: put a skull on the most serious flagged player when they join.
-- In a raid this needs leader or assist; in a party anyone can mark.

local _, ns = ...

local Skull = {}
ns.Skull = Skull

local SKULL = 8

function Skull.Mark(unit)
    if not ns.db.settings.autoSkull or not unit or not UnitExists(unit) then return end
    if IsInRaid() and not (UnitIsGroupLeader("player") or UnitIsGroupAssistant("player")) then return end
    if GetRaidTargetIndex(unit) ~= SKULL then
        SetRaidTarget(unit, SKULL)
    end
end
