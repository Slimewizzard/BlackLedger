-- "Make suggestion": builds a Discord post with proof for the master list
-- curator. Two modes:
--   add    - propose a player for the master list (ends with the master line)
--   remove - ask for a master entry to be removed (ends with the line to delete)
--
-- SuggestDialog.Open({ mode, first, surname, entry })

local _, ns = ...

local Kit = ns.Kit
local LF = ns.ListFormat
local Names = ns.Names
local Evidence = ns.Evidence
local SP = ns.SuggestPost

local SuggestDialog = {}
ns.SuggestDialog = SuggestDialog

local MAX_CHAT_ROWS = 8
local SNAP_MINUTES = 15

local f, mode
local firstBox, surnameBox, sevChoice, catChoice, reasonBox, reasonLabel
local storyEdit, storyLabel, whereBox, witnessBox, proofBox, personalCheck, status
local chatRows, chatEmpty, chatLabel
local addOnly = {}

local function CurrentKey()
    return Names.Key(firstBox:GetText(), surnameBox:GetText())
end

local function RefreshChat()
    local key = CurrentKey()
    local items = key and Evidence.For(key) or {}
    local name = Names.Join(Names.Normalize(firstBox:GetText(), surnameBox:GetText())) or "?"
    local start = math.max(1, #items - MAX_CHAT_ROWS + 1)
    for i, row in ipairs(chatRows) do
        local item = items[start + i - 1]
        if item then
            row.item = item
            row.line = Evidence.Format(item, name)
            row.label:SetText(row.line)
            row:SetChecked(false)
            row:Show()
            row.label:Show()
        else
            row.item = nil
            row:Hide()
            row.label:Hide()
        end
    end
    if #items == 0 then
        chatEmpty:SetText(ns.db.settings.evidence
            and "No chat lines from this player recorded this session."
            or "Recording is off (Settings > Recording).")
        chatEmpty:Show()
    else
        chatEmpty:Hide()
    end
end

local function WhereText()
    local place = Kit.Zone()
    return date("%Y-%m-%d %H:%M") .. (place ~= "" and (", " .. place) or "")
end

local function GroupNames(skipKey)
    local out = {}
    for key, m in pairs(ns.Group.Members()) do
        if key ~= skipKey then out[#out + 1] = Names.Join(m.first, m.surname) end
    end
    table.sort(out)
    return table.concat(out, ", ")
end

local function AppendProof(file)
    local text = Names.Trim(proofBox:GetText()) or ""
    if not text:find(file, 1, true) then
        proofBox:SetText(text == "" and file or (text .. ", " .. file))
    end
end

local function RecentSnaps()
    local out = {}
    for _, s in ipairs(ns.Snaps) do
        if time() - s.t <= SNAP_MINUTES * 60 then out[#out + 1] = s.file end
    end
    return table.concat(out, ", ")
end

local function SetMode(m)
    mode = m
    for _, w in ipairs(addOnly) do w:SetShown(m == "add") end
    f.title:SetText(m == "remove" and "Suggest removal from the master list" or "Suggest for the master list")
    reasonLabel:SetText(m == "remove" and "Why remove" or "Reason")
    storyLabel:SetText(m == "remove" and "Details" or "What happened")
end

local function SaveSuggestion(key, entry, text)
    local list = ns.db.suggestions
    for i = #list, 1, -1 do
        if list[i].key == key and list[i].mode == mode and list[i].status == "pending" then table.remove(list, i) end
    end
    list[#list + 1] = { key = key, mode = mode, date = ns.Today(), status = "pending", entry = entry, post = text }
    ns.Fire("SUGGESTIONS_CHANGED")
end

local function CreatePost()
    local first, surname = Names.Normalize(firstBox:GetText(), surnameBox:GetText())
    local key = Names.Key(first, surname)
    if not key then
        status:SetText("|cffff5555Enter both first name and surname.|r")
        return
    end
    local reporter = Names.Join(Names.Self()) or "?"
    local chat = {}
    for _, row in ipairs(chatRows) do
        if row.item and row:GetChecked() then chat[#chat + 1] = row.line end
    end

    local s = {
        mode = mode, story = storyEdit:GetText(), where = whereBox:GetText(), reporter = reporter,
        witnesses = witnessBox:GetText(), chat = chat, proof = proofBox:GetText(),
    }
    local entry
    if mode == "add" then
        local date = SP.DateFrom(s.where, ns.Today())
        if not date and (Names.Trim(s.where) or ""):match("^%d%d%d%d%-") then
            status:SetText("|cffff5555When / where: the date must be YYYY-MM-DD and not in the future.|r")
            return
        end
        local err
        entry, err = LF.ValidateEntry({
            first = first, surname = surname, severity = sevChoice:GetValue(), category = catChoice:GetValue(),
            reason = reasonBox:GetText(), addedBy = reporter, date = date or ns.Today(),
            location = SP.LocationFrom(s.where),
        })
        if not entry then
            status:SetText("|cffff5555" .. err .. "|r")
            return
        end
    else
        local master = ns.db.master.entries[key]
        if not master then
            status:SetText("|cffff5555" .. Names.Join(first, surname) .. " is not on the master list.|r")
            return
        end
        if (Names.Trim(reasonBox:GetText()) or "") == "" then
            status:SetText("|cffff5555Say why they should be removed.|r")
            return
        end
        entry = master
        s.reason = reasonBox:GetText()
        s.masterLine = LF.FormatLine(master)
    end
    s.entry = entry

    local text, dropped = SP.Build(s)
    SaveSuggestion(key, entry, text)
    if mode == "add" and personalCheck:GetChecked() then ns.Personal.Set(entry) end

    f:Hide()
    local hint = ("Press |cffffffffCtrl+C|r, then paste it in |cffffffff%s|r on Discord and attach your screenshots."):format(ns.LINKS.channel)
    if dropped > 0 then
        hint = hint .. ("\n|cffffd100%d older chat line(s) were left out to stay under Discord's 2000 characters.|r"):format(dropped)
    end
    Kit.ShowCopy("Suggestion for Discord", text, hint)
end

local function Label(text, x, y)
    local l = Kit.Label(f, text)
    l:SetPoint("TOPLEFT", x, y - 3)
    return l
end

local function Build()
    f = Kit.Window("BlackLedgerSuggestFrame", 560, 660, "Suggest for the master list")
    local L, X = 24, 130

    local y = -54
    Label("Player", L, y)
    firstBox = Kit.Input(f, 140, 40)
    firstBox:SetPoint("TOPLEFT", X, y)
    surnameBox = Kit.Input(f, 170, 40)
    surnameBox:SetPoint("LEFT", firstBox, "RIGHT", 12, 0)
    firstBox:SetScript("OnEditFocusLost", RefreshChat)
    surnameBox:SetScript("OnEditFocusLost", RefreshChat)

    y = y - 32
    local sevLabel = Label("Severity", L, y)
    sevChoice = Kit.Choice(f, 110, Kit.SeverityOptions())
    sevChoice:SetPoint("TOPLEFT", X - 6, y)
    local catLabel = Kit.Label(f, "Category")
    catLabel:SetPoint("LEFT", sevChoice, "RIGHT", 16, 0)
    catChoice = Kit.Choice(f, 110, Kit.CategoryOptions())
    catChoice:SetPoint("LEFT", catLabel, "RIGHT", 8, 0)
    addOnly = { sevLabel, sevChoice, catLabel, catChoice }

    y = y - 32
    reasonLabel = Label("Reason", L, y)
    reasonBox = Kit.Input(f, 395, LF.MAX_REASON)
    reasonBox:SetPoint("TOPLEFT", X, y)
    local reasonHint = Kit.Label(f, "one line, shown in tooltips", "GameFontDisableSmall")
    reasonHint:SetPoint("TOPLEFT", reasonBox, "BOTTOMLEFT", 0, -1)
    addOnly[#addOnly + 1] = reasonHint

    y = y - 34
    storyLabel = Label("What happened", L, y)
    local storyBox
    storyBox, storyEdit = Kit.TextArea(f, 512, 84, "BlackLedgerSuggestStory")
    storyBox:SetPoint("TOPLEFT", L, y - 20)

    y = y - 112
    Label("When / where", L, y)
    whereBox = Kit.Input(f, 395, 200)
    whereBox:SetPoint("TOPLEFT", X, y)

    y = y - 30
    Label("Witnesses", L, y)
    witnessBox = Kit.Input(f, 285, 300)
    witnessBox:SetPoint("TOPLEFT", X, y)
    local addGroup = Kit.Button(f, "Add my group", 104, function()
        local names = GroupNames(CurrentKey())
        if names == "" then return end
        local cur = Names.Trim(witnessBox:GetText()) or ""
        witnessBox:SetText(cur == "" and names or (cur .. ", " .. names))
    end)
    addGroup:SetPoint("LEFT", witnessBox, "RIGHT", 6, 0)

    y = y - 32
    chatLabel = Label("Chat evidence", L, y)
    local chatHint = Kit.Label(f, "tick the lines to include", "GameFontDisableSmall")
    chatHint:SetPoint("LEFT", chatLabel, "RIGHT", 8, 0)
    local chatBox = Kit.Box(f)
    chatBox:SetPoint("TOPLEFT", L, y - 20)
    chatBox:SetSize(512, MAX_CHAT_ROWS * 19 + 12)
    chatRows = {}
    for i = 1, MAX_CHAT_ROWS do
        local row = CreateFrame("CheckButton", nil, chatBox, "UICheckButtonTemplate")
        row:SetSize(20, 20)
        row:SetPoint("TOPLEFT", 6, -6 - (i - 1) * 19)
        row.label = chatBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.label:SetPoint("LEFT", row, "RIGHT", 2, 0)
        row.label:SetWidth(470)
        row.label:SetJustifyH("LEFT")
        row.label:SetWordWrap(false)
        chatRows[i] = row
    end
    chatEmpty = Kit.Label(chatBox, "", "GameFontDisable")
    chatEmpty:SetPoint("CENTER")

    y = y - 20 - (MAX_CHAT_ROWS * 19 + 12) - 12
    Label("Proof", L, y)
    proofBox = Kit.Input(f, 285, 300)
    proofBox:SetPoint("TOPLEFT", X, y)
    local snap = Kit.Button(f, "Screenshot", 104, function() Kit.Snap(AppendProof) end)
    snap:SetPoint("LEFT", proofBox, "RIGHT", 6, 0)
    local proofHint = Kit.Label(f, "screenshot file names or links; attach the files in Discord", "GameFontDisableSmall")
    proofHint:SetPoint("TOPLEFT", proofBox, "BOTTOMLEFT", 0, -1)

    y = y - 34
    personalCheck = Kit.Check(f, "Also add to my personal list (warns you while the guild decides)")
    personalCheck:SetPoint("TOPLEFT", L - 4, y)
    addOnly[#addOnly + 1] = personalCheck
    addOnly[#addOnly + 1] = personalCheck.label

    status = Kit.Label(f, "", "GameFontHighlightSmall")
    status:SetPoint("BOTTOMLEFT", 24, 50)
    status:SetPoint("RIGHT", f, "RIGHT", -24, 0)

    local create = Kit.Button(f, "Create post", 120, CreatePost)
    create:SetPoint("BOTTOMLEFT", 22, 20)
    local cancel = Kit.Button(f, "Cancel", 90, function() f:Hide() end)
    cancel:SetPoint("BOTTOMRIGHT", -22, 20)

    Kit.TabChain({ firstBox, surnameBox, reasonBox, storyEdit, whereBox, witnessBox, proofBox })
end

function SuggestDialog.Open(opts)
    opts = opts or {}
    if not f then Build() end

    local first, surname = opts.first, opts.surname
    if not first and UnitExists("target") and UnitIsPlayer("target") and not UnitIsUnit("target", "player") then
        first, surname = Names.FromUnit("target")
    end
    local key = Names.Key(first, surname)
    local e = opts.entry or (key and ((opts.mode ~= "remove" and ns.db.personal[key]) or ns.db.master.entries[key]))

    SetMode(opts.mode or "add")
    firstBox:SetText(first or "")
    surnameBox:SetText(surname or "")
    sevChoice:SetValue(e and e.severity or "watch")
    catChoice:SetValue(e and e.category or "other")
    reasonBox:SetText((mode == "add" and e and e.reason) or "")
    storyEdit:SetText("")
    -- An existing flag keeps its own date and place, not now and where you stand.
    local where = WhereText()
    if mode == "add" and e and LF.IsDate(e.date) and (e.date < ns.Today() or e.location) then
        where = e.date .. (e.location and (", " .. e.location) or "")
    end
    whereBox:SetText(where)
    witnessBox:SetText("")
    proofBox:SetText(RecentSnaps())
    personalCheck:SetChecked(true)
    status:SetText("")
    RefreshChat()
    f:Show()

    if firstBox:GetText() == "" then firstBox:SetFocus()
    elseif reasonBox:GetText() == "" then reasonBox:SetFocus()
    else storyEdit:SetFocus() end
end

function ns.Slash.suggest(rest)
    local _, first, surname = Names.Parse(rest or "")
    SuggestDialog.Open({ mode = "add", first = first, surname = surname })
end
