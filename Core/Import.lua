-- Import planning and applying, kept free of the WoW API (the db is passed in)
-- so it is unit tested. The window (UI/ImportExport.lua) only calls these.
--
-- Master import: replaces the whole master list; warns when the version is
--                not newer than the one stored.
-- Personal import: merges; new names are added, names already on your list
--                with different details are only replaced when asked.

local _, ns = ...
ns = ns or {}

local LF = ns.ListFormat
local Names = ns.Names
local Import = {}
ns.Import = Import

local function Count(t)
    local n = 0
    for _ in pairs(t) do n = n + 1 end
    return n
end
Import.Count = Count

-- Returns a plan table; plan.error is set when the text can't be imported.
function Import.Plan(text, db, fromEditBox)
    local parsed, err = LF.Parse(text, fromEditBox)
    if not parsed then return { error = err } end

    local plan = { kind = parsed.kind, parsed = parsed }
    if parsed.kind == "MASTER" then
        plan.fromVersion = db.master.version or 0
        plan.diff = LF.Diff(db.master.entries, parsed.entries)
        plan.notNewer = parsed.version <= plan.fromVersion
    else
        plan.new, plan.same, plan.conflict, plan.onMaster = {}, {}, {}, {}
        for _, key in ipairs(LF.SortedKeys(parsed.entries)) do
            local mine = db.personal[key]
            if not mine then
                plan.new[#plan.new + 1] = key
            elseif LF.SameEntry(mine, parsed.entries[key]) then
                plan.same[#plan.same + 1] = key
            else
                plan.conflict[#plan.conflict + 1] = key
            end
            if db.master.entries[key] then plan.onMaster[#plan.onMaster + 1] = key end
        end
    end
    return plan
end

-- Pending suggestions that the master list now reflects become "accepted":
-- an "add" whose player is on it, a "remove" whose player is gone.
function Import.ResolveSuggestions(db)
    local n = 0
    for _, s in ipairs(db.suggestions or {}) do
        if s.status == "pending" then
            local present = db.master.entries[s.key] ~= nil
            if (s.mode == "add" and present) or (s.mode == "remove" and not present) then
                s.status = "accepted"
                n = n + 1
            end
        end
    end
    return n
end

-- opts.replace: personal conflicts take the imported entry. opts.now: timestamp.
-- Returns a one-line result for chat.
function Import.Apply(plan, db, opts)
    opts = opts or {}
    local p = plan.parsed
    if plan.kind == "MASTER" then
        local newest = db.master.newest
        db.master = { version = p.version, date = p.date, importedAt = opts.now, entries = p.entries }
        if newest and newest.version > p.version then db.master.newest = newest end
        local d = plan.diff
        local accepted = Import.ResolveSuggestions(db)
        return ("Master list v%d imported: %d players (+%d new, -%d removed, %d changed).%s")
            :format(p.version, p.count, #d.added, #d.removed, #d.changed,
                accepted > 0 and (" " .. accepted .. " of your suggestions made it in.") or "")
    end
    local added, replaced = 0, 0
    for _, key in ipairs(plan.new) do
        db.personal[key] = p.entries[key]; added = added + 1
    end
    if opts.replace then
        for _, key in ipairs(plan.conflict) do
            db.personal[key] = p.entries[key]; replaced = replaced + 1
        end
    end
    return ("Personal import: %d added, %d replaced, %d kept as they were.")
        :format(added, replaced, #plan.same + (opts.replace and 0 or #plan.conflict))
end

local RED, YELLOW, GREEN, GREY = "|cffff5555", "|cffffd100", "|cff55dd55", "|cff999999"

local function NameList(keys, entries, max)
    local out = {}
    for i, key in ipairs(keys) do
        if i > max then
            out[#out + 1] = ("and %d more"):format(#keys - max)
            break
        end
        local e = entries[key]
        out[#out + 1] = e and Names.Join(e.first, e.surname) or key
    end
    return table.concat(out, ", ")
end

-- Human-readable summary for the window (WoW colour codes).
function Import.Describe(plan, db, opts)
    opts = opts or {}
    if plan.error then return RED .. plan.error .. "|r" end
    local p = plan.parsed
    local lines = {}
    local function add(s) lines[#lines + 1] = s end

    if plan.kind == "MASTER" then
        add(("Master list |cffffffffv%d|r (%s) — %d players"):format(p.version, p.date, p.count))
        if plan.notNewer then
            add(YELLOW .. ("Not newer than your current master (v%d). Importing will replace it anyway."):format(plan.fromVersion) .. "|r")
        elseif plan.fromVersion > 0 then
            add(("Update from v%d:"):format(plan.fromVersion))
        end
        local d = plan.diff
        if #d.added > 0 then add(GREEN .. "+" .. #d.added .. " new:|r " .. NameList(d.added, p.entries, 8)) end
        if #d.removed > 0 then add(RED .. "-" .. #d.removed .. " removed:|r " .. NameList(d.removed, db.master.entries, 8)) end
        if #d.changed > 0 then add(YELLOW .. #d.changed .. " changed:|r " .. NameList(d.changed, p.entries, 8)) end
        if #d.added + #d.removed + #d.changed == 0 then add(GREY .. "No changes to the players on it." .. "|r") end
    else
        add(("Personal list%s (%s) — %d players"):format(p.exporter and (" from |cffffffff" .. p.exporter .. "|r") or "", p.date, p.count))
        if #plan.new > 0 then add(GREEN .. #plan.new .. " new:|r " .. NameList(plan.new, p.entries, 8)) end
        if #plan.same > 0 then add(GREY .. #plan.same .. " already on your list unchanged.|r") end
        if #plan.conflict > 0 then
            add(YELLOW .. #plan.conflict .. " already on your list with different details:|r "
                .. NameList(plan.conflict, p.entries, 8)
                .. (opts.replace and " — will be replaced." or " — kept as yours (tick 'Replace' to overwrite)."))
        end
        if #plan.onMaster > 0 then add(GREY .. #plan.onMaster .. " also on the master list.|r") end
    end

    if (p.format or 1) < LF.FORMAT then
        add(GREY .. "Old list format, without locations. It imports fine; exporting writes the new format.|r")
    end

    if #p.rejected > 0 then
        add(RED .. #p.rejected .. " line(s) rejected:|r")
        for i, r in ipairs(p.rejected) do
            if i > 6 then add(("  ...and %d more"):format(#p.rejected - 6)); break end
            add(("  line %d: %s"):format(r.line, r.reason))
        end
    end
    return table.concat(lines, "\n")
end

-- The personal list as text, ready to share or to send to the maintainer.
function Import.ExportPersonal(db, date, exporter)
    return LF.Serialize({ kind = "PERSONAL", date = date, exporter = exporter }, db.personal)
end

-- For the curator: the imported master list in the current format, under a
-- new version so everyone is told about it. Also how old-format lists migrate.
function Import.ExportMaster(db, version, date)
    return LF.Serialize({ kind = "MASTER", version = version, date = date }, db.master.entries)
end
