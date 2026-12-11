-- Namespace, printing, events, internal callbacks and the slash command.

local addonName, ns = ...

ns.name = addonName
ns.version = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(addonName, "Version") or "dev"

-- Raw link so the browser shows plain text that pastes straight into Import.
ns.LINKS = {
    repo = "https://github.com/Slimewizzard/BlackLedger",
    master = "https://raw.githubusercontent.com/Slimewizzard/BlackLedger-MasterList/refs/heads/main/Dawnwatch-MasterList",
    channel = "your guild's suggestion channel",
}

-- Chat can't open a browser, so the link opens the copy window instead (UI/ImportExport.lua).
ns.LATEST_LINK = "|cff71d5ff|Haddon:BlackLedger:latest|h[Get the new list]|h|r"

local PREFIX = "|cffb0302f[Black Ledger]|r "

function ns.Print(fmt, ...)
    local msg = select("#", ...) > 0 and fmt:format(...) or fmt
    DEFAULT_CHAT_FRAME:AddMessage(PREFIX .. msg)
end

function ns.Debug(fmt, ...)
    if ns.db and ns.db.settings.debug then ns.Print("|cff888888" .. fmt .. "|r", ...) end
end

function ns.Plural(n, word)
    return n .. " " .. word .. (n == 1 and "" or "s")
end

function ns.Today()
    return date("%Y-%m-%d")
end

-- Event dispatch: ns.On(event, fn) allows several listeners per event.
local frame = CreateFrame("Frame")
local listeners = {}

function ns.On(event, fn)
    if not listeners[event] then
        listeners[event] = {}
        frame:RegisterEvent(event)
    end
    table.insert(listeners[event], fn)
end

frame:SetScript("OnEvent", function(_, event, ...)
    for _, fn in ipairs(listeners[event]) do fn(...) end
end)

-- Internal callbacks: "LISTS_CHANGED", "SUGGESTIONS_CHANGED".
local callbacks = {}

function ns.Listen(name, fn)
    callbacks[name] = callbacks[name] or {}
    table.insert(callbacks[name], fn)
end

function ns.Fire(name, ...)
    for _, fn in ipairs(callbacks[name] or {}) do
        local ok, err = pcall(fn, ...)
        if not ok then ns.Print("|cffff5555error in %s: %s|r", name, tostring(err)) end
    end
end

-- Slash commands: ns.Slash[cmd] = function(rest) ... end
ns.Slash = {}

local HELP = {
    "/blackledger - open the window",
    "/blackledger flag [First Surname] - flag a player (or your target)",
    "/blackledger suggest [First Surname] - suggest a player for the master list",
    "/blackledger scan - check your group now",
    "/blackledger snap - take a screenshot for a suggestion",
    "/blackledger check First Surname - is this player flagged?",
    "/blackledger add First Surname ; watch|avoid ; category ; reason - quick flag",
    "/blackledger remove First Surname - remove from your personal list",
    "/blackledger import | export - Import / Export window",
    "/blackledger settings - open settings",
    "/blackledger status - list versions and counts",
    "/blackledger curator [First Surname | clear] - show or set your curator",
    "/blackledger debug - toggle debug output",
}

function ns.Slash.help()
    ns.Print("v%s commands:", ns.version)
    for _, line in ipairs(HELP) do ns.Print("  %s", line) end
end

function ns.Slash.debug()
    ns.db.settings.debug = not ns.db.settings.debug
    ns.Print("debug %s", ns.db.settings.debug and "on" or "off")
end

SLASH_BLACKLEDGER1 = "/blackledger"
SlashCmdList.BLACKLEDGER = function(msg)
    local cmd, rest = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
    cmd = cmd:lower()
    local fn = ns.Slash[cmd ~= "" and cmd or "open"] or ns.Slash.help
    fn(rest)
end

-- Addon compartment (the TOC's AddonCompartmentFunc).
function BlackLedger_OnCompartmentClick(_, button)
    if button == "RightButton" then
        ns.Slash.settings()
    else
        ns.Slash.open()
    end
end
