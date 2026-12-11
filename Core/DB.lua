-- SavedVariables: BlackLedgerDB.

local _, ns = ...

local SCHEMA = 1

local DEFAULT_SETTINGS = {
    -- Alerts
    alertGroup = true,
    alertInvite = true,
    alertWhisper = true,
    alertSound = true,
    cardSeconds = 20,
    minSeverity = "watch",
    mutedCategories = {},
    -- Interface
    alertTooltip = true,
    tooltipDetails = true,
    minimap = true,
    minimapAngle = 215,
    autoSkull = false,
    -- Recording
    evidence = true,
    evidenceLines = 30,
    evidenceKeep = false,
    evidenceTypes = {
        say = true, party = true, whisper = true, guild = true,
        emote = true, channel = false, loot = true, trade = true,
    },
    -- Lists & data
    syncVersion = true,
    shareMaster = true,
    -- curator = "First Surname" (unset by default; see Core/Sync.lua)
    debug = false,
}

local function FillDefaults(target, defaults)
    for k, v in pairs(defaults) do
        if type(v) == "table" then
            if type(target[k]) ~= "table" then target[k] = {} end
            FillDefaults(target[k], v)
        elseif target[k] == nil then
            target[k] = v
        end
    end
end

ns.On("ADDON_LOADED", function(name)
    if name ~= ns.name then return end

    BlackLedgerDB = BlackLedgerDB or {}
    local db = BlackLedgerDB
    db.schema = db.schema or SCHEMA
    db.master = db.master or { version = 0, date = nil, importedAt = nil, entries = {} }
    db.personal = db.personal or {}
    db.suggestions = db.suggestions or {}
    db.settings = db.settings or {}
    FillDefaults(db.settings, DEFAULT_SETTINGS)

    ns.db = db
    ns.Fire("DB_READY")
end)
