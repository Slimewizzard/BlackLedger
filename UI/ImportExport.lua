-- Import / Export window: paste a list, Check shows what will change,
-- Import applies it. Export puts your personal list in the box, selected.
-- The logic lives in Core/Import.lua; this file is only frames.

local _, ns = ...

local Import = ns.Import
local Kit = ns.Kit
local LF = ns.ListFormat
local Names = ns.Names

local UI = {}
ns.ImportUI = UI

local frame, editBox, summary, statusLine, checkButton, importButton, replaceBox
local plan

local HINT = "|cff999999Paste the master list (from GitHub) or someone's personal list above, then press Check.|r"

local function ReplaceChecked()
    return replaceBox and replaceBox:GetChecked() and true or false
end

local function RefreshStatus()
    statusLine:SetText(ns.Match.ListStatus())
end

local function SetPlan(p)
    plan = p
    importButton:Disable()
    replaceBox:Hide()
    replaceBox.label:Hide()
    if not plan then return end

    summary:SetText(Import.Describe(plan, ns.db, { replace = ReplaceChecked() }))
    if plan.error then return end

    if plan.kind == "MASTER" then
        importButton:SetText(plan.notNewer and "Import anyway" or ("Import master v%d"):format(plan.parsed.version))
        importButton:Enable()
    else
        importButton:SetText("Merge into my list")
        if #plan.conflict > 0 then
            replaceBox:Show()
            replaceBox.label:Show()
        end
        if #plan.new > 0 or (#plan.conflict > 0 and ReplaceChecked()) then importButton:Enable() end
    end
end

local function OnCheck()
    editBox:ClearFocus()
    SetPlan(Import.Plan(editBox:GetText(), ns.db, true))
end

local function ApplyPlan(p)
    local msg = Import.Apply(p, ns.db, { replace = ReplaceChecked(), now = time() })
    ns.Match.Rebuild()
    ns.Print(msg)
    if p.kind == "MASTER" then
        ns.Fire("MASTER_IMPORTED")
        ns.Fire("SUGGESTIONS_CHANGED")
    end
    return msg
end

local function OnImport()
    if not plan or plan.error then return end
    local msg = ApplyPlan(plan)
    SetPlan(nil)
    summary:SetText("|cff55dd55" .. msg .. "|r")
    RefreshStatus()
end

local function OnExport()
    local count = Import.Count(ns.db.personal)
    local text = Import.ExportPersonal(ns.db, ns.Today(), Names.Join(Names.Self()))
    editBox:SetText(LF.EscapeEditBox(text))
    SetPlan(nil)
    summary:SetText(("Your personal list (%s) is selected below. Press |cffffffffCtrl+C|r to copy it.")
        :format(ns.Plural(count, "player")))
    editBox:SetFocus()
    editBox:HighlightText()
end

local function OnExportMaster()
    local m = ns.db.master
    SetPlan(nil)
    if m.version == 0 then
        summary:SetText("|cffff5555No master list imported, so there is nothing to export.|r")
        return
    end
    local version = m.version + 1
    editBox:SetText(LF.EscapeEditBox(Import.ExportMaster(ns.db, version, ns.Today())))
    summary:SetText(("The master list as |cffffffffv%d|r (%s, current format) is selected below. Press |cffffffffCtrl+C|r and replace the GitHub file with it.")
        :format(version, ns.Plural(Import.Count(m.entries), "player")))
    editBox:SetFocus()
    editBox:HighlightText()
end

local function OnClear()
    editBox:SetText("")
    SetPlan(nil)
    summary:SetText(HINT)
    editBox:SetFocus()
end

local function Button(parent, text, width, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width, 24)
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    return b
end

local function Build()
    frame = CreateFrame("Frame", "BlackLedgerImportFrame", UIParent, "BackdropTemplate")
    frame:SetSize(620, 500)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile = true, tileSize = 32, edgeSize = 32,
        insets = { left = 11, right = 12, top = 12, bottom = 11 },
    })
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:SetClampedToScreen(true)
    frame:Hide()
    tinsert(UISpecialFrames, "BlackLedgerImportFrame")

    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -6, -6)

    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOP", 0, -20)
    title:SetText("|cffb0302fBlack Ledger|r — Import / Export")

    statusLine = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    statusLine:SetPoint("TOP", title, "BOTTOM", 0, -8)

    -- Text area: a bordered box holding a scroll frame with a multi-line edit box.
    local box = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    box:SetPoint("TOPLEFT", 22, -66)
    box:SetPoint("TOPRIGHT", -22, -66)
    box:SetHeight(230)
    box:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    box:SetBackdropColor(0, 0, 0, 0.8)

    local scroll = CreateFrame("ScrollFrame", "BlackLedgerImportScroll", box, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 8, -8)
    scroll:SetPoint("BOTTOMRIGHT", -28, 8)

    editBox = CreateFrame("EditBox", nil, scroll)
    editBox:SetMultiLine(true)
    editBox:SetAutoFocus(false)
    editBox:SetMaxLetters(0)
    editBox:SetFontObject(ChatFontNormal)
    editBox:SetWidth(540)
    editBox:SetHeight(214)
    editBox:SetScript("OnEscapePressed", editBox.ClearFocus)
    editBox:SetScript("OnTextChanged", function(_, userInput)
        if userInput and plan then
            SetPlan(nil)
            summary:SetText(HINT)
        end
    end)
    if ScrollingEdit_OnCursorChanged and ScrollingEdit_OnUpdate then
        editBox:SetScript("OnCursorChanged", ScrollingEdit_OnCursorChanged)
        editBox:SetScript("OnUpdate", function(self, elapsed) ScrollingEdit_OnUpdate(self, elapsed, scroll) end)
    end
    scroll:SetScrollChild(editBox)
    scroll:EnableMouse(true)
    scroll:SetScript("OnMouseDown", function() editBox:SetFocus() end)

    summary = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    summary:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 6, -10)
    summary:SetPoint("TOPRIGHT", box, "BOTTOMRIGHT", -6, -10)
    summary:SetHeight(120)
    summary:SetJustifyH("LEFT")
    summary:SetJustifyV("TOP")
    summary:SetWordWrap(true)
    summary:SetText(HINT)

    checkButton = Button(frame, "Check", 90, OnCheck)
    checkButton:SetPoint("BOTTOMLEFT", 22, 20)

    importButton = Button(frame, "Import", 150, OnImport)
    importButton:SetPoint("LEFT", checkButton, "RIGHT", 6, 0)
    importButton:Disable()

    local clear = Button(frame, "Clear", 70, OnClear)
    clear:SetPoint("BOTTOMRIGHT", -22, 20)

    local export = Button(frame, "Export my list", 120, OnExport)
    export:SetPoint("RIGHT", clear, "LEFT", -6, 0)

    local exportMaster = Button(frame, "Export master", 110, OnExportMaster)
    exportMaster:SetPoint("RIGHT", export, "LEFT", -6, 0)

    replaceBox = CreateFrame("CheckButton", nil, frame, "UICheckButtonTemplate")
    replaceBox:SetSize(24, 24)
    replaceBox:SetPoint("BOTTOMLEFT", checkButton, "TOPLEFT", -2, 6)
    replaceBox.label = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    replaceBox.label:SetPoint("LEFT", replaceBox, "RIGHT", 2, 0)
    replaceBox.label:SetText("Replace my existing entries with the imported ones")
    replaceBox:SetScript("OnClick", function() if plan then SetPlan(plan) end end)
    replaceBox:Hide()
    replaceBox.label:Hide()

    frame:SetScript("OnShow", RefreshStatus)
end

function UI.Show()
    if not frame then Build() end
    frame:Show()
    RefreshStatus()
end

function UI.Toggle()
    if frame and frame:IsShown() then frame:Hide() else UI.Show() end
end

function ns.Slash.import()
    UI.Show()
    editBox:SetFocus()
end

--------------------------------------------------------------------------
-- Get the latest master list: the GitHub link ready to copy, then Import.
--------------------------------------------------------------------------

local latest

local function LatestStatus()
    local m = ns.db.master
    local mine = m.version > 0
        and ("You have |cffffffffv%d|r (%s)."):format(m.version, m.date or "?")
        or "You don't have a master list yet."
    local newest = m.newest
    if newest and newest.version > m.version then
        return ("|cffffd100v%d is out|r, reported by %s. %s"):format(newest.version, newest.from or "someone", mine)
    end
    return mine
end

local function BuildLatest()
    latest = Kit.Window("BlackLedgerLatestFrame", 520, 260, "Get the latest master list")

    latest.status = Kit.Label(latest, "", "GameFontHighlight")
    latest.status:SetPoint("TOPLEFT", 24, -50)
    latest.status:SetWidth(472)

    latest.url = Kit.LinkInput(latest, 466, ns.LINKS.master)
    latest.url:SetPoint("TOPLEFT", 28, -76)

    local steps = Kit.Label(latest, table.concat({
        "1. Press |cffffffffCtrl+C|r to copy the link, then open it in your browser.",
        "2. On that page press |cffffffffCtrl+A|r and |cffffffffCtrl+C|r.",
        "3. Press |cffffffffOpen Import|r, paste with |cffffffffCtrl+V|r, then Check and Import.",
    }, "\n"), "GameFontHighlight")
    steps:SetPoint("TOPLEFT", 24, -110)
    steps:SetWidth(472)
    steps:SetSpacing(4)

    local open = Kit.Button(latest, "Open Import", 120, function()
        latest:Hide()
        ns.Slash.import()
    end)
    open:SetPoint("BOTTOMLEFT", 22, 20)
    local close = Kit.Button(latest, "Close", 90, function() latest:Hide() end)
    close:SetPoint("BOTTOMRIGHT", -22, 20)
end

function UI.ShowGetLatest()
    if not latest then BuildLatest() end
    latest.status:SetText(LatestStatus())
    latest:Show()
    latest.url:ShowUrl()
end

--------------------------------------------------------------------------
-- A list from your curator (Core/Sync.lua): ask before importing.
--------------------------------------------------------------------------

-- Plans again at click time: the lists may have changed while the popup was open.
local function CuratorPlan(text)
    local p = Import.Plan(text, ns.db, false)
    if p.error or p.kind ~= "MASTER" or p.parsed.version <= (ns.db.master.version or 0) then return nil end
    return p
end

StaticPopupDialogs.BLACKLEDGER_CURATOR_LIST = {
    text = "%s",
    button1 = "Import",
    button2 = "Not now",
    button3 = "Review",
    OnAccept = function(_, data)
        local p = data and CuratorPlan(data.text)
        if p then ApplyPlan(p) end
    end,
    OnAlt = function(_, data)
        if not data then return end
        UI.Show()
        editBox:SetText(LF.EscapeEditBox(data.text))
        OnCheck()
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
}

ns.Listen("CURATOR_LIST", function(text, sender, version)
    local p = CuratorPlan(text)
    if not p or p.parsed.version ~= version then
        ns.Print("|cffff5555Your curator %s sent a master list Black Ledger couldn't use.|r %s", sender, ns.LATEST_LINK)
        return
    end
    local d = p.diff
    local changes = (#d.added + #d.removed + #d.changed == 0) and "no changes to the players on it"
        or ("+%d new, -%d removed, %d changed"):format(#d.added, #d.removed, #d.changed)
    local message = ("|cffb0302fBlack Ledger|r\n\nYour curator |cffffffff%s|r has a new master list:\n|cffffffffv%d|r (%s), %s.\n\nImport it?")
        :format(sender, p.parsed.version, p.parsed.date, changes)
    local popup = StaticPopup_Show("BLACKLEDGER_CURATOR_LIST", message)
    if popup then popup.data = { text = text } end
end)

-- Post-hook so every client version reaches us, whatever it does with "addon:" links itself.
if SetItemRef then
    hooksecurefunc("SetItemRef", function(link)
        if type(link) == "string" and link:find("^addon:BlackLedger:latest") then UI.ShowGetLatest() end
    end)
end

function ns.Slash.export()
    UI.Show()
    OnExport()
end
