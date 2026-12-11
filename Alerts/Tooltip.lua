-- Black Ledger lines on player tooltips (mouseover, target, nameplates):
--
--   Black Ledger: AVOID — scam
--   Took 200g deposit for a carry, logged off
--   Master list · added by Mod One, 2026-11-20        (grey, optional)
--
-- Uses TooltipDataProcessor (works on Forever, as Social Diary's tooltip shows).
-- Reading the unit is wrapped in pcall: some values can come back restricted
-- (combat, instances), and then the tooltip is left exactly as Blizzard built it.

local _, ns = ...

local Names = ns.Names
local Match = ns.Match

local REASON_CHARS = 70

-- Cuts a line to fit, without splitting a UTF-8 character.
local function Cut(text, max)
    if #text <= max then return text end
    text = text:sub(1, max):gsub("[\192-\255][\128-\191]*$", "")
    return text .. "\226\128\166"
end

local function SourceText(m)
    if m.personal and m.master then return "Master + personal list" end
    return m.personal and "Personal list" or "Master list"
end

local function NameFromTooltip(tooltip, data)
    if data and type(data.guid) == "string" and not data.guid:find("^Player%-") then
        return nil -- an NPC or pet
    end
    local unit = tooltip.GetUnit and select(2, tooltip:GetUnit())
    if unit then
        local first, surname = Names.FromUnit(unit)
        if surname then return first, surname end
    end
    -- Fallback: the tooltip's first line is the name.
    local line = data and data.lines and data.lines[1]
    if line and type(line.leftText) == "string" then
        return Names.Normalize(line.leftText)
    end
end

local function OnUnitTooltip(tooltip, data)
    if not ns.db or not ns.db.settings.alertTooltip or not tooltip.AddLine then return end

    local okName, first, surname = pcall(NameFromTooltip, tooltip, data)
    if not okName or not surname then return end

    local m = Match.ByName(first, surname)
    if not m then return end
    local e = m.entry
    local color = Match.SEVERITY_COLOR[e.severity] or "ffffff"

    tooltip:AddLine(("|cffb0302fBlack Ledger:|r |cff%s%s|r — %s"):format(color, e.severity:upper(), e.category), 1, 1, 1)
    tooltip:AddLine(Cut(e.reason, REASON_CHARS), 0.9, 0.9, 0.9, true)
    if ns.db.settings.tooltipDetails then
        tooltip:AddLine(("%s · added by %s, %s"):format(SourceText(m), e.addedBy, e.date), 0.6, 0.6, 0.6)
        if e.location then tooltip:AddLine("Where: " .. Cut(e.location, REASON_CHARS), 0.6, 0.6, 0.6) end
    end
end

ns.OnUnitTooltip = OnUnitTooltip

if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, OnUnitTooltip)
end
