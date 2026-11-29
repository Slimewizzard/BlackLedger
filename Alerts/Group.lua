-- Group alerts. GROUP_ROSTER_UPDATE fires on every group change, so who
-- was already alerted is remembered (as Obsidian did):
--   joins            -> alert
--   subgroup moves   -> nothing (already alerted)
--   leaves + rejoins -> alert again (forgotten when they left)
--   /blackledger scan    -> lists everyone flagged, alerted or not

local _, ns = ...

local Names = ns.Names
local Match = ns.Match

local Group = {}
ns.Group = Group

local alerted = {}

function Group.Units()
    local units = {}
    if IsInRaid() then
        for i = 1, GetNumGroupMembers() do units[#units + 1] = "raid" .. i end
    elseif IsInGroup() then
        for i = 1, GetNumSubgroupMembers() do units[#units + 1] = "party" .. i end
    end
    return units
end

-- key -> { unit, first, surname }, without yourself or names not loaded yet.
function Group.Members()
    local members = {}
    for _, unit in ipairs(Group.Units()) do
        if UnitExists(unit) and not UnitIsUnit(unit, "player") then
            local ok, key, first, surname = pcall(Names.KeyFromUnit, unit)
            if ok and key then members[key] = { unit = unit, first = first, surname = surname } end
        end
    end
    return members
end

local function SortHits(a, b)
    local ra = Match.SEVERITY_RANK[a.match.entry.severity] or 0
    local rb = Match.SEVERITY_RANK[b.match.entry.severity] or 0
    if ra ~= rb then return ra > rb end
    return a.match.key < b.match.key
end

function Group.Scan(force)
    if not ns.db then return end
    local members = Group.Members()

    for key in pairs(alerted) do
        if not members[key] then alerted[key] = nil end
    end
    if not force and not ns.db.settings.alertGroup then return end

    local hits = {}
    for key, member in pairs(members) do
        local m = Match.ByKey(key)
        if m and (force or (not alerted[key] and Match.ShouldAlert(m))) then
            alerted[key] = true
            hits[#hits + 1] = { match = m, unit = member.unit }
        end
    end

    if #hits == 0 then
        if force then
            ns.Print(IsInGroup() and "No flagged players in your group." or "You are not in a group.")
        end
        return
    end
    table.sort(hits, SortHits)

    for _, hit in ipairs(hits) do ns.Print(Match.Describe(hit.match)) end
    if ns.Skull then ns.Skull.Mark(hits[1].unit) end
    if ns.Card then ns.Card.Show(force and "scan" or "group", hits) end
end

-- Someone you just flagged yourself: no pop-up about them while they stay.
function Group.MarkSeen(key)
    if key and Group.Members()[key] then alerted[key] = true end
end

local pending
function Group.Schedule()
    if pending then return end
    pending = true
    C_Timer.After(0.5, function()
        pending = false
        Group.Scan(false)
    end)
end

ns.On("GROUP_ROSTER_UPDATE", Group.Schedule)
ns.On("PLAYER_ENTERING_WORLD", function(isLogin, isReload)
    if isLogin or isReload then C_Timer.After(3, Group.Schedule) end
end)
ns.Listen("LISTS_CHANGED", Group.Schedule)

function ns.Slash.scan()
    Group.Scan(true)
end
