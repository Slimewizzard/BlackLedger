-- Flag a player on your personal list, or edit your entry.
--
-- FlagDialog.Open({ first, surname, entry = existing personal entry (edit),
--                   from = an entry to copy fields from (e.g. a master entry) })
-- With no name given, your current target is used. The cursor starts in the
-- first empty field (usually Reason).

local _, ns = ...

local Kit = ns.Kit
local LF = ns.ListFormat
local Names = ns.Names

local FlagDialog = {}
ns.FlagDialog = FlagDialog

local f, firstBox, surnameBox, sevChoice, catChoice, reasonBox, status, editingKey

local function Save(thenSuggest)
    local first, surname = Names.Normalize(firstBox:GetText(), surnameBox:GetText())
    local key, e, replaced = ns.Personal.Set({
        first = first, surname = surname,
        severity = sevChoice:GetValue(), category = catChoice:GetValue(),
        reason = reasonBox:GetText(),
        addedBy = Names.Join(Names.Self()) or "?", date = ns.Today(),
    })
    if not key then
        status:SetText("|cffff5555" .. tostring(e) .. "|r")
        return
    end
    if editingKey and editingKey ~= key then ns.Personal.Remove(editingKey) end
    ns.Print("%s %s on your personal list.", Names.Join(e.first, e.surname), (replaced or editingKey) and "updated" or "added")
    f:Hide()
    if thenSuggest then
        ns.SuggestDialog.Open({ mode = "add", first = e.first, surname = e.surname, entry = e })
    end
end

local function Build()
    f = Kit.Window("BlackLedgerFlagFrame", 440, 250, "Flag a player")

    local y = -56
    local nameLabel = Kit.Label(f, "Player")
    nameLabel:SetPoint("TOPLEFT", 24, y - 3)
    firstBox = Kit.Input(f, 130, 40)
    firstBox:SetPoint("TOPLEFT", 112, y)
    surnameBox = Kit.Input(f, 160, 40)
    surnameBox:SetPoint("LEFT", firstBox, "RIGHT", 12, 0)
    local hint = Kit.Label(f, "first name / surname", "GameFontDisableSmall")
    hint:SetPoint("TOPLEFT", firstBox, "BOTTOMLEFT", 0, -1)

    y = y - 40
    local sevLabel = Kit.Label(f, "Severity")
    sevLabel:SetPoint("TOPLEFT", 24, y - 3)
    sevChoice = Kit.Choice(f, 110, Kit.SeverityOptions())
    sevChoice:SetPoint("TOPLEFT", 106, y)
    local catLabel = Kit.Label(f, "Category")
    catLabel:SetPoint("LEFT", sevChoice, "RIGHT", 16, 0)
    catChoice = Kit.Choice(f, 110, Kit.CategoryOptions())
    catChoice:SetPoint("LEFT", catLabel, "RIGHT", 8, 0)

    y = y - 36
    local reasonLabel = Kit.Label(f, "Reason")
    reasonLabel:SetPoint("TOPLEFT", 24, y - 3)
    reasonBox = Kit.Input(f, 300, LF.MAX_REASON)
    reasonBox:SetPoint("TOPLEFT", 112, y)
    local count = Kit.Label(f, "", "GameFontDisableSmall")
    count:SetPoint("TOPRIGHT", reasonBox, "BOTTOMRIGHT", 0, -1)
    reasonBox:SetScript("OnTextChanged", function(self)
        count:SetText(("%d / %d"):format(#self:GetText(), LF.MAX_REASON))
    end)
    reasonBox:SetScript("OnEnterPressed", function() Save(false) end)

    Kit.TabChain({ firstBox, surnameBox, reasonBox })

    status = Kit.Label(f, "", "GameFontHighlightSmall")
    status:SetPoint("TOPLEFT", 24, y - 34)
    status:SetPoint("RIGHT", f, "RIGHT", -24, 0)
    status:SetWordWrap(true)

    local save = Kit.Button(f, "Save", 90, function() Save(false) end)
    save:SetPoint("BOTTOMLEFT", 22, 20)
    local suggest = Kit.Button(f, "Save & suggest…", 130, function() Save(true) end)
    suggest:SetPoint("LEFT", save, "RIGHT", 6, 0)
    local cancel = Kit.Button(f, "Cancel", 90, function() f:Hide() end)
    cancel:SetPoint("BOTTOMRIGHT", -22, 20)
end

function FlagDialog.Open(opts)
    opts = opts or {}
    if not f then Build() end

    local first, surname = opts.first, opts.surname
    if not first and UnitExists("target") and UnitIsPlayer("target") and not UnitIsUnit("target", "player") then
        first, surname = Names.FromUnit("target")
    end
    local e = opts.entry or opts.from
    editingKey = opts.entry and LF.Key(opts.entry) or nil

    f.title:SetText(editingKey and "Edit your flag" or "Flag a player")
    firstBox:SetText(first or (e and e.first) or "")
    surnameBox:SetText(surname or (e and e.surname) or "")
    sevChoice:SetValue(e and e.severity or "watch")
    catChoice:SetValue(e and e.category or "other")
    reasonBox:SetText(e and e.reason or "")
    status:SetText(editingKey and "" or "|cff999999Saved to your personal list only. Use 'Save & suggest' to propose it for the master list.|r")
    f:Show()

    if firstBox:GetText() == "" then firstBox:SetFocus()
    elseif surnameBox:GetText() == "" then surnameBox:SetFocus()
    else reasonBox:SetFocus() end
end

function ns.Slash.flag(rest)
    local _, first, surname = Names.Parse(rest or "")
    if rest and rest ~= "" and not first then first = Names.Normalize(rest) end
    FlagDialog.Open({ first = first, surname = surname })
end
