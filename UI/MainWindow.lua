-- The main window: Master / Personal / Suggestions tabs, a search box and
-- filters, the list, and a detail panel with actions for the selected row.

local _, ns = ...

local Kit = ns.Kit
local Names = ns.Names
local LF = ns.ListFormat

local MainWindow = {}
ns.MainWindow = MainWindow

local NUM_ROWS, ROW_H = 12, 20
local LIST_W = 690
local COLS = {
    { x = 4, w = 168 },     -- name
    { x = 176, w = 66 },    -- severity / type
    { x = 246, w = 66 },    -- category / status
    { x = 316, w = 282 },   -- reason
    { x = 604, w = 80 },    -- date
}
local HEADERS = {
    master = { "Name", "Severity", "Category", "Reason", "Added" },
    personal = { "Name", "Severity", "Category", "Reason", "Added" },
    suggestions = { "Name", "Type", "Status", "Reason", "Date" },
}
local STATUS_COLOR = { pending = "ffd100", accepted = "55dd55", rejected = "999999" }

local f, scroll, rowButtons, headerLabels, emptyText, countText, statusLine
local searchBox, sevFilter, catFilter, tabs, detail, latestButton, askButton
local tab = "personal"
local data = {}
local selected = {}

--------------------------------------------------------------------------
-- Data
--------------------------------------------------------------------------

local function Matches(e, needle, key)
    local sev, cat = sevFilter:GetValue(), catFilter:GetValue()
    if sev ~= "all" and e.severity ~= sev then return false end
    if cat ~= "all" and e.category ~= cat then return false end
    if needle == "" then return true end
    return key:find(needle, 1, true) or e.reason:lower():find(needle, 1, true)
        or (e.addedBy or ""):lower():find(needle, 1, true)
end

local function BuildData()
    wipe(data)
    local needle = (searchBox:GetText() or ""):lower()
    if tab == "suggestions" then
        for _, s in ipairs(ns.db.suggestions) do
            local e = s.entry or {}
            if not e.reason or Matches(e, needle, s.key) then
                data[#data + 1] = { id = s, key = s.key, s = s, e = e }
            end
        end
        table.sort(data, function(a, b)
            if a.s.date ~= b.s.date then return a.s.date > b.s.date end
            return a.key < b.key
        end)
    else
        local list = tab == "master" and ns.db.master.entries or ns.db.personal
        for _, key in ipairs(LF.SortedKeys(list)) do
            local e = list[key]
            if Matches(e, needle, key) then data[#data + 1] = { id = key, key = key, e = e } end
        end
    end
end

--------------------------------------------------------------------------
-- Detail panel
--------------------------------------------------------------------------

local function SelectedRow()
    local id = selected[tab]
    for _, d in ipairs(data) do
        if d.id == id then return d end
    end
end

local function SetAction(i, text, fn)
    local b = detail.buttons[i]
    if text then
        b:SetText(text)
        b.fn = fn
        b:Show()
    else
        b:Hide()
    end
end

local function UpdateDetail()
    local d = SelectedRow()
    if not d then
        detail.name:SetText("")
        detail.meta:SetText("")
        detail.reason:SetText("|cff999999Select a player to see details.|r")
        for i = 1, 3 do SetAction(i) end
        return
    end
    local e = d.e
    local name = Names.Join(e.first, e.surname) or d.key
    detail.name:SetText(("%s  %s"):format(name, e.severity and Kit.Sev(e.severity) or ""))

    if tab == "suggestions" then
        local s = d.s
        detail.meta:SetText(("%s suggestion · %s · |cff%s%s|r"):format(
            s.mode == "remove" and "Removal" or "Add", s.date, STATUS_COLOR[s.status] or "ffffff", s.status))
        detail.reason:SetText(e.reason or "")
        SetAction(1, "Copy post", function() Kit.ShowCopy("Suggestion for Discord", s.post or "",
            ("Press |cffffffffCtrl+C|r, then paste it in |cffffffff%s|r."):format(ns.LINKS.channel)) end)
        SetAction(2, s.status == "rejected" and "Mark pending" or "Mark rejected", function()
            s.status = s.status == "rejected" and "pending" or "rejected"
            ns.Fire("SUGGESTIONS_CHANGED")
        end)
        SetAction(3, "Delete", function()
            Kit.Confirm(("Delete your suggestion about %s?"):format(name), function()
                for i, x in ipairs(ns.db.suggestions) do
                    if x == s then table.remove(ns.db.suggestions, i) break end
                end
                ns.Fire("SUGGESTIONS_CHANGED")
            end)
        end)
        return
    end

    local onOther = tab == "master" and ns.db.personal[d.key] or (tab == "personal" and ns.db.master.entries[d.key])
    detail.meta:SetText(("%s · added by %s · %s%s%s"):format(e.category, e.addedBy, e.date,
        e.location and (" · " .. e.location) or "",
        onOther and (tab == "master" and " · |cff99ccffalso on your personal list|r" or " · |cff99ccffalso on the master list|r") or ""))
    detail.reason:SetText(e.reason)

    if tab == "master" then
        SetAction(1, "Copy to personal", function()
            ns.FlagDialog.Open({ from = e, first = e.first, surname = e.surname })
        end)
        SetAction(2, "Suggest removal…", function()
            ns.SuggestDialog.Open({ mode = "remove", first = e.first, surname = e.surname, entry = e })
        end)
        SetAction(3)
    else
        SetAction(1, "Edit", function() ns.FlagDialog.Open({ entry = e }) end)
        SetAction(2, onOther and "Suggest (on master)" or "Suggest for master…", function()
            ns.SuggestDialog.Open({ mode = "add", first = e.first, surname = e.surname, entry = e })
        end)
        SetAction(3, "Remove", function()
            Kit.Confirm(("Remove %s from your personal list?"):format(name), function()
                ns.Personal.Remove(d.key)
                ns.Print("%s removed from your personal list.", name)
            end)
        end)
    end
end

--------------------------------------------------------------------------
-- List
--------------------------------------------------------------------------

local EMPTY = {
    master = "No master list yet.\nPress |cffffffffGet latest list…|r below to fetch it from GitHub.",
    personal = "Nobody flagged yet.\nRight-click a player and choose |cffffffffFlag with Black Ledger|r, or use |cffffffffFlag player…|r above.",
    suggestions = "No suggestions yet.\nSelect someone on your personal list and press |cffffffffSuggest for master…|r.",
}

local function UpdateRows()
    local offset = FauxScrollFrame_GetOffset(scroll)
    FauxScrollFrame_Update(scroll, #data, NUM_ROWS, ROW_H)
    for i, row in ipairs(rowButtons) do
        local d = data[offset + i]
        if d then
            local e = d.e
            row.id = d.id
            row.cols[1]:SetText(Names.Join(e.first, e.surname) or d.key)
            if tab == "suggestions" then
                row.cols[2]:SetText(d.s.mode == "remove" and "removal" or "add")
                row.cols[3]:SetText(("|cff%s%s|r"):format(STATUS_COLOR[d.s.status] or "ffffff", d.s.status))
                row.cols[5]:SetText(d.s.date)
            else
                row.cols[2]:SetText(Kit.Sev(e.severity))
                row.cols[3]:SetText(e.category)
                row.cols[5]:SetText(e.date)
            end
            row.cols[4]:SetText(e.reason or "")
            row.selected:SetShown(selected[tab] == d.id)
            row:Show()
        else
            row:Hide()
        end
    end
    if #data == 0 then
        local filtered = (searchBox:GetText() or "") ~= "" or sevFilter:GetValue() ~= "all" or catFilter:GetValue() ~= "all"
        emptyText:SetText(filtered and "Nothing matches your search or filters." or EMPTY[tab])
        emptyText:Show()
    else
        emptyText:Hide()
    end
    countText:SetText(ns.Plural(#data, tab == "suggestions" and "suggestion" or "player"))
end

function MainWindow.Refresh()
    if not f or not f:IsShown() then return end
    statusLine:SetText(ns.Match.ListStatus())
    for i, label in ipairs(headerLabels) do label:SetText(HEADERS[tab][i]) end
    for key, b in pairs(tabs) do
        if key == tab then b:LockHighlight() else b:UnlockHighlight() end
    end
    local master = ns.db.master
    local newer = master.newest and master.newest.version > master.version and master.newest.version
    latestButton:SetText(newer and ("Get v%d…"):format(newer) or "Get latest list…")
    latestButton:SetShown(tab == "master")
    askButton:SetShown(tab == "master" and ns.Sync.Curator() ~= nil)
    BuildData()
    UpdateRows()
    UpdateDetail()
end

local function SetTab(t)
    tab = t
    FauxScrollFrame_SetOffset(scroll, 0)
    scroll:SetVerticalScroll(0)
    MainWindow.Refresh()
end

--------------------------------------------------------------------------
-- Build
--------------------------------------------------------------------------

local function Build()
    f = Kit.Window("BlackLedgerMainFrame", 760, 560, "|cffb0302fBlack Ledger|r")

    statusLine = Kit.Label(f, "", "GameFontHighlightSmall")
    statusLine:SetPoint("TOP", 0, -42)

    -- Tabs and top buttons
    tabs = {}
    local prev
    for _, t in ipairs({ { "master", "Master list" }, { "personal", "My list" }, { "suggestions", "My suggestions" } }) do
        local b = Kit.Button(f, t[2], 112, function() SetTab(t[1]) end)
        if prev then b:SetPoint("LEFT", prev, "RIGHT", 4, 0) else b:SetPoint("TOPLEFT", 22, -62) end
        tabs[t[1]] = b
        prev = b
    end
    local settings = Kit.Button(f, "Settings", 84, function() ns.Slash.settings() end)
    settings:SetPoint("TOPRIGHT", -22, -62)
    local imp = Kit.Button(f, "Import / Export", 118, function() ns.ImportUI.Show() end)
    imp:SetPoint("RIGHT", settings, "LEFT", -4, 0)
    local flag = Kit.Button(f, "Flag player…", 104, function() ns.FlagDialog.Open() end)
    flag:SetPoint("RIGHT", imp, "LEFT", -4, 0)

    -- Search and filters
    searchBox = CreateFrame("EditBox", nil, f, "SearchBoxTemplate")
    searchBox:SetSize(200, 20)
    searchBox:SetPoint("TOPLEFT", 30, -94)
    searchBox:SetAutoFocus(false)
    searchBox:HookScript("OnTextChanged", function()
        FauxScrollFrame_SetOffset(scroll, 0)
        scroll:SetVerticalScroll(0)
        MainWindow.Refresh()
    end)
    sevFilter = Kit.Choice(f, 130, Kit.SeverityOptions(true), MainWindow.Refresh)
    sevFilter:SetPoint("LEFT", searchBox, "RIGHT", 12, 0)
    catFilter = Kit.Choice(f, 130, Kit.CategoryOptions(true), MainWindow.Refresh)
    catFilter:SetPoint("LEFT", sevFilter, "RIGHT", 4, 0)
    countText = Kit.Label(f, "", "GameFontDisableSmall")
    countText:SetPoint("TOPRIGHT", -26, -98)

    -- Column headers
    headerLabels = {}
    for i, c in ipairs(COLS) do
        local l = Kit.Label(f, "", "GameFontNormalSmall")
        l:SetPoint("TOPLEFT", 24 + c.x, -124)
        l:SetWidth(c.w)
        headerLabels[i] = l
    end

    -- List
    local listBox = Kit.Box(f)
    listBox:SetPoint("TOPLEFT", 20, -138)
    listBox:SetSize(LIST_W + 30, NUM_ROWS * ROW_H + 8)
    listBox:SetBackdropColor(0, 0, 0, 0.4)

    scroll = CreateFrame("ScrollFrame", "BlackLedgerListScroll", f, "FauxScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 24, -142)
    scroll:SetSize(LIST_W, NUM_ROWS * ROW_H)
    scroll:SetScript("OnVerticalScroll", function(self, offset)
        FauxScrollFrame_OnVerticalScroll(self, offset, ROW_H, UpdateRows)
    end)

    rowButtons = {}
    for i = 1, NUM_ROWS do
        local row = CreateFrame("Button", nil, f)
        row:SetFrameLevel(listBox:GetFrameLevel() + 3)
        row:SetSize(LIST_W, ROW_H)
        row:SetPoint("TOPLEFT", 24, -142 - (i - 1) * ROW_H)
        row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        row.selected = row:CreateTexture(nil, "BACKGROUND")
        row.selected:SetAllPoints()
        row.selected:SetColorTexture(0.69, 0.19, 0.18, 0.35)
        row.cols = {}
        for c, col in ipairs(COLS) do
            local fs = row:CreateFontString(nil, "OVERLAY", c == 4 and "GameFontHighlightSmall" or "GameFontHighlight")
            fs:SetPoint("LEFT", col.x, 0)
            fs:SetWidth(col.w)
            fs:SetJustifyH("LEFT")
            fs:SetWordWrap(false)
            row.cols[c] = fs
        end
        row:SetScript("OnClick", function(self)
            selected[tab] = self.id
            UpdateRows()
            UpdateDetail()
        end)
        row:SetScript("OnDoubleClick", function()
            local b = detail.buttons[1]
            if b:IsShown() and b.fn then b.fn() end
        end)
        rowButtons[i] = row
    end

    emptyText = Kit.Label(listBox, "", "GameFontDisable")
    emptyText:SetPoint("CENTER", listBox, "CENTER")
    emptyText:SetJustifyH("CENTER")

    -- Detail panel
    detail = Kit.Box(f)
    detail:SetPoint("TOPLEFT", listBox, "BOTTOMLEFT", 0, -10)
    detail:SetSize(LIST_W + 30, 112)
    detail.name = Kit.Label(detail, "", "GameFontNormalLarge")
    detail.name:SetPoint("TOPLEFT", 12, -10)
    detail.meta = Kit.Label(detail, "", "GameFontDisableSmall")
    detail.meta:SetPoint("TOPLEFT", detail.name, "BOTTOMLEFT", 0, -4)
    detail.reason = Kit.Label(detail, "", "GameFontHighlight")
    detail.reason:SetPoint("TOPLEFT", detail.meta, "BOTTOMLEFT", 0, -8)
    detail.reason:SetWidth(520)
    detail.reason:SetWordWrap(true)
    detail.buttons = {}
    for i = 1, 3 do
        local b = Kit.Button(detail, "", 150, function(self) if self.fn then self.fn() end end)
        b:SetPoint("TOPRIGHT", -10, -10 - (i - 1) * 30)
        detail.buttons[i] = b
    end

    local addonPage = Kit.Button(f, "Addon on GitHub…", 130, function()
        Kit.ShowLink("Black Ledger on GitHub", ns.LINKS.repo,
            "Press |cffffffffCtrl+C|r to copy the link, then open it in your browser. New versions and the full guide are there.")
    end)
    addonPage:SetPoint("BOTTOMLEFT", 22, 18)

    local help = Kit.Label(f, "Double-click a row for its first action.", "GameFontDisableSmall")
    help:SetPoint("LEFT", addonPage, "RIGHT", 10, 0)

    latestButton = Kit.Button(f, "Get latest list…", 140, function() ns.ImportUI.ShowGetLatest() end)
    latestButton:SetPoint("BOTTOMRIGHT", -22, 18)
    askButton = Kit.Button(f, "Ask curator", 110, function()
        local ok, err = ns.Sync.AskCurator()
        if not ok then ns.Print(err) end
    end)
    askButton:SetPoint("RIGHT", latestButton, "LEFT", -6, 0)

    f:SetScript("OnShow", MainWindow.Refresh)
end

function MainWindow.Show(t)
    if not f then Build() end
    if t then tab = t end
    f:Show()
    MainWindow.Refresh()
end

function MainWindow.Toggle()
    if f and f:IsShown() then f:Hide() else MainWindow.Show() end
end

-- Opens the window on a player: their personal entry if there is one, else master.
function MainWindow.ShowEntry(key)
    if not f then Build() end
    tab = ns.db.personal[key] and "personal" or "master"
    selected[tab] = key
    searchBox:SetText("")
    sevFilter:SetValue("all")
    catFilter:SetValue("all")
    f:Show()
    MainWindow.Refresh()
    for i, d in ipairs(data) do
        if d.id == key then
            local offset = math.max(0, math.min(i - 1, #data - NUM_ROWS))
            FauxScrollFrame_SetOffset(scroll, offset)
            scroll:SetVerticalScroll(offset * ROW_H)
            UpdateRows()
            break
        end
    end
end

ns.Listen("LISTS_CHANGED", MainWindow.Refresh)
ns.Listen("SUGGESTIONS_CHANGED", MainWindow.Refresh)
ns.Listen("CURATOR_CHANGED", MainWindow.Refresh)

function ns.Slash.open()
    MainWindow.Toggle()
end
