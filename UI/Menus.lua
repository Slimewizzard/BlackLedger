-- Right-click menu entries on players (target frame, party/raid frames,
-- chat names, friends, guild roster). The menu context gives a name and a
-- surname (no GUID), or a unit to read them from.

local _, ns = ...

local Kit = ns.Kit
local Names = ns.Names
local Match = ns.Match

local TAGS = {
    "MENU_UNIT_PLAYER",
    "MENU_UNIT_ENEMY_PLAYER",
    "MENU_UNIT_PARTY",
    "MENU_UNIT_RAID_PLAYER",
    "MENU_UNIT_RAID",
    "MENU_UNIT_FRIEND",
    "MENU_UNIT_TARGET",
    "MENU_UNIT_FOCUS",
    "MENU_UNIT_COMMUNITIES_GUILD_MEMBER",
}

local function NameFromContext(ctx)
    if not ctx then return nil end
    if ctx.unit and UnitExists(ctx.unit) then
        if not UnitIsPlayer(ctx.unit) or UnitIsUnit(ctx.unit, "player") then return nil end
        local first, surname = Names.FromUnit(ctx.unit)
        if surname then return first, surname end
    end
    return Names.Normalize(ctx.name, ctx.surname)
end

local function OnMenu(_, root, ctx)
    local ok, first, surname = pcall(NameFromContext, ctx)
    if not ok or not surname then return end
    local key = Names.Key(first, surname)
    if key == Names.Key(Names.Self()) then return end

    local m = Match.ByKey(key)
    root:CreateDivider()
    root:CreateTitle("Black Ledger")
    if m then
        root:CreateButton(("%s %s — show entry"):format(Kit.Sev(m.entry.severity), m.entry.category), function()
            ns.MainWindow.ShowEntry(key)
        end)
    end
    root:CreateButton(m and m.personal and "Edit my flag…" or "Flag with Black Ledger…", function()
        ns.FlagDialog.Open({ first = first, surname = surname, entry = m and m.personal, from = m and m.master })
    end)
    root:CreateButton(m and m.master and "Suggest removal…" or "Suggest for master list…", function()
        ns.SuggestDialog.Open({ mode = (m and m.master) and "remove" or "add", first = first, surname = surname,
            entry = m and (m.master or m.personal) })
    end)

    local curatorKey, curatorName = ns.Sync.Curator()
    local name = Names.Join(first, surname)
    if key == curatorKey then
        root:CreateButton("Stop using as my curator", function()
            ns.Sync.SetCurator(nil)
            ns.Print("%s is no longer your curator.", name)
        end)
    elseif ns.Sync.InGuild(key) then
        root:CreateButton("Set as my curator…", function()
            local function Set()
                ns.Sync.SetCurator(name)
                ns.Print("%s is now your curator. Their new master lists will be offered to you.", name)
            end
            if curatorName then
                Kit.Confirm(("Replace your curator %s with %s?"):format(curatorName, name), Set)
            else
                Set()
            end
        end)
    end
end

if Menu and Menu.ModifyMenu then
    for _, tag in ipairs(TAGS) do
        Menu.ModifyMenu(tag, OnMenu)
    end
end
