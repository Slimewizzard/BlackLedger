-- Small widget kit on plain Blizzard templates, shared by every window.

local _, ns = ...

local LF = ns.ListFormat
local Kit = {}
ns.Kit = Kit

Kit.SEV_COLOR = { watch = "ffd100", avoid = "ff3030" }

function Kit.Sev(sev)
    return ("|cff%s%s|r"):format(Kit.SEV_COLOR[sev] or "ffffff", (sev or "?"):upper())
end

local DIALOG_BACKDROP = {
    bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
    edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
    tile = true, tileSize = 32, edgeSize = 32,
    insets = { left = 11, right = 12, top = 12, bottom = 11 },
}

local BOX_BACKDROP = {
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 16,
    insets = { left = 4, right = 4, top = 4, bottom = 4 },
}
Kit.BOX_BACKDROP = BOX_BACKDROP

-- A movable dialog window with a title and a close button; Escape closes it.
function Kit.Window(name, width, height, title)
    local f = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
    f:SetSize(width, height)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:SetBackdrop(DIALOG_BACKDROP)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetClampedToScreen(true)
    f:Hide()
    tinsert(UISpecialFrames, name)

    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -6, -6)
    f.close = close

    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    f.title:SetPoint("TOP", 0, -20)
    f.title:SetText(title or "")
    return f
end

function Kit.Box(parent)
    local box = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    box:SetBackdrop(BOX_BACKDROP)
    box:SetBackdropColor(0, 0, 0, 0.75)
    box:SetBackdropBorderColor(0.6, 0.6, 0.6, 1)
    return box
end

function Kit.Label(parent, text, font)
    local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontNormal")
    fs:SetJustifyH("LEFT")
    fs:SetText(text or "")
    return fs
end

function Kit.Button(parent, text, width, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width or 100, 22)
    b:SetText(text)
    if onClick then b:SetScript("OnClick", onClick) end
    return b
end

function Kit.Input(parent, width, maxLetters)
    local e = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    e:SetAutoFocus(false)
    e:SetSize(width, 20)
    e:SetMaxLetters(maxLetters or 0)
    e:SetScript("OnEscapePressed", e.ClearFocus)
    e:SetScript("OnEnterPressed", e.ClearFocus)
    return e
end

-- Tab / Shift-Tab between edit boxes.
function Kit.TabChain(boxes)
    for i, e in ipairs(boxes) do
        e:SetScript("OnTabPressed", function()
            local step = IsShiftKeyDown() and -1 or 1
            local nextBox = boxes[(i - 1 + step) % #boxes + 1]
            nextBox:SetFocus()
        end)
    end
end

-- A bordered, scrolling multi-line edit box. Returns box, editBox.
function Kit.TextArea(parent, width, height, name)
    local box = Kit.Box(parent)
    box:SetSize(width, height)

    local scroll = CreateFrame("ScrollFrame", name, box, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 6, -6)
    scroll:SetPoint("BOTTOMRIGHT", -26, 6)

    local e = CreateFrame("EditBox", nil, scroll)
    e:SetMultiLine(true)
    e:SetAutoFocus(false)
    e:SetMaxLetters(0)
    e:SetFontObject(ChatFontNormal)
    e:SetWidth(width - 36)
    e:SetHeight(height - 12)
    e:SetScript("OnEscapePressed", e.ClearFocus)
    if ScrollingEdit_OnCursorChanged and ScrollingEdit_OnUpdate then
        e:SetScript("OnCursorChanged", ScrollingEdit_OnCursorChanged)
        e:SetScript("OnUpdate", function(self, elapsed) ScrollingEdit_OnUpdate(self, elapsed, scroll) end)
    end
    scroll:SetScrollChild(e)
    scroll:EnableMouse(true)
    scroll:SetScript("OnMouseDown", function() e:SetFocus() end)
    box.scroll = scroll
    return box, e
end

function Kit.Check(parent, label, onClick)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(24, 24)
    cb.label = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    cb.label:SetPoint("LEFT", cb, "RIGHT", 2, 1)
    cb.label:SetJustifyH("LEFT")
    cb.label:SetText(label or "")
    if onClick then cb:SetScript("OnClick", function(self) onClick(self:GetChecked() and true or false) end) end
    return cb
end

-- A dropdown-like button. options = { { value = v, text = "Label" }, ... }.
-- Uses the modern MenuUtil when present, otherwise cycles on click.
function Kit.Choice(parent, width, options, onChange)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width, 22)
    b.options = options

    function b:SetValue(v)
        self.value = v
        for _, o in ipairs(self.options) do
            if o.value == v then self:SetText(o.text .. "  |cff999999v|r") return end
        end
        self:SetText(tostring(v))
    end

    function b:GetValue() return self.value end

    local function Pick(v)
        b:SetValue(v)
        if onChange then onChange(v) end
    end

    b:SetScript("OnClick", function(self)
        if MenuUtil and MenuUtil.CreateContextMenu then
            MenuUtil.CreateContextMenu(self, function(_, root)
                for _, o in ipairs(self.options) do
                    root:CreateRadio(o.text, function() return self.value == o.value end, function() Pick(o.value) end)
                end
            end)
        else
            local idx = 1
            for i, o in ipairs(self.options) do if o.value == self.value then idx = i end end
            Pick(self.options[idx % #self.options + 1].value)
        end
    end)
    b:SetValue(options[1].value)
    return b
end

-- "Zone - Subzone" where you stand.
function Kit.Zone()
    local zone, sub = GetRealZoneText() or "", GetSubZoneText() or ""
    return (sub ~= "" and sub ~= zone) and (zone .. " - " .. sub) or zone
end

function Kit.SeverityOptions(withAll)
    local o = {}
    if withAll then o[#o + 1] = { value = "all", text = "All severities" } end
    for _, s in ipairs(LF.SEVERITIES) do o[#o + 1] = { value = s, text = Kit.Sev(s) } end
    return o
end

function Kit.CategoryOptions(withAll)
    local o = {}
    if withAll then o[#o + 1] = { value = "all", text = "All categories" } end
    for _, c in ipairs(LF.CATEGORIES) do o[#o + 1] = { value = c, text = c } end
    return o
end

-- Yes/No question.
StaticPopupDialogs.BLACKLEDGER_CONFIRM = {
    text = "%s",
    button1 = YES or "Yes",
    button2 = NO or "No",
    OnAccept = function(_, data) if data then data() end end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
}

function Kit.Confirm(text, onAccept)
    local popup = StaticPopup_Show("BLACKLEDGER_CONFIRM", text)
    if popup then popup.data = onAccept end
end

--------------------------------------------------------------------------
-- Copy box: read-only text, selected, for Ctrl+C.
--------------------------------------------------------------------------

local copy
function Kit.ShowCopy(title, text, hint)
    if not copy then
        copy = Kit.Window("BlackLedgerCopyFrame", 600, 460, "")
        local box, e = Kit.TextArea(copy, 556, 330, "BlackLedgerCopyScroll")
        box:SetPoint("TOP", 0, -50)
        copy.edit = e
        e:SetScript("OnTextChanged", function(self, userInput)
            if userInput then
                self:SetText(copy.text)
                self:HighlightText()
            end
        end)
        e:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
        copy.hint = Kit.Label(copy, "", "GameFontHighlight")
        copy.hint:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 4, -10)
        copy.hint:SetPoint("RIGHT", box, "RIGHT", -4, 0)
        copy.hint:SetWordWrap(true)
        local done = Kit.Button(copy, "Close", 90, function() copy:Hide() end)
        done:SetPoint("BOTTOMRIGHT", -22, 20)
    end
    copy.title:SetText(title)
    copy.text = LF.EscapeEditBox(text)
    copy.edit:SetText(copy.text)
    copy.hint:SetText(hint or "Press |cffffffffCtrl+C|r to copy.")
    copy:Show()
    copy.edit:SetFocus()
    copy.edit:HighlightText()
end

--------------------------------------------------------------------------
-- Links: the game can't open a browser, so a URL is shown selected for Ctrl+C.
--------------------------------------------------------------------------

-- A one-line box that always holds url (typing puts it back).
function Kit.LinkInput(parent, width, url)
    local e = Kit.Input(parent, width, 0)
    e.url = url
    e:SetScript("OnTextChanged", function(self, userInput)
        if userInput then
            self:SetText(self.url)
            self:HighlightText()
        end
    end)
    e:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    function e:ShowUrl(newUrl)
        self.url = newUrl or self.url
        self:SetText(self.url)
        self:SetCursorPosition(0)
        self:SetFocus()
        self:HighlightText()
    end
    return e
end

local link
function Kit.ShowLink(title, url, text)
    if not link then
        link = Kit.Window("BlackLedgerLinkFrame", 520, 170, "")
        link.url = Kit.LinkInput(link, 466, url)
        link.url:SetPoint("TOPLEFT", 28, -52)
        link.text = Kit.Label(link, "", "GameFontHighlight")
        link.text:SetPoint("TOPLEFT", 24, -84)
        link.text:SetWidth(472)
        link.text:SetWordWrap(true)
        local done = Kit.Button(link, "Close", 90, function() link:Hide() end)
        done:SetPoint("BOTTOMRIGHT", -22, 20)
    end
    link.title:SetText(title)
    link.text:SetText(text or "Press |cffffffffCtrl+C|r to copy the link, then open it in your browser.")
    link:Show()
    link.url:ShowUrl(url)
end

--------------------------------------------------------------------------
-- Screenshots for proof
--------------------------------------------------------------------------

ns.Snaps = {}

local function ScreenshotName(t)
    local fmt = (C_CVar and C_CVar.GetCVar and C_CVar.GetCVar("screenshotFormat")) or (GetCVar and GetCVar("screenshotFormat")) or "jpeg"
    local ext = ({ jpeg = "jpg", jpg = "jpg", png = "png", tga = "tga" })[fmt] or "jpg"
    return date("WoWScrnShot_%m%d%y_%H%M%S", t) .. "." .. ext
end

-- Hides Black Ledger's windows, takes a screenshot, shows them again.
-- callback(fileName) gets the expected file name in the Screenshots folder.
function Kit.Snap(callback)
    local hidden = {}
    for _, name in ipairs({ "BlackLedgerMainFrame", "BlackLedgerSuggestFrame", "BlackLedgerFlagFrame", "BlackLedgerCopyFrame",
        "BlackLedgerImportFrame", "BlackLedgerSettingsFrame" }) do
        local f = _G[name]
        if f and f:IsShown() then
            f:Hide()
            hidden[#hidden + 1] = f
        end
    end
    C_Timer.After(0.1, function()
        local t = time()
        Screenshot()
        local file = ScreenshotName(t)
        table.insert(ns.Snaps, { t = t, file = file })
        while #ns.Snaps > 5 do table.remove(ns.Snaps, 1) end
        C_Timer.After(0.4, function()
            for _, f in ipairs(hidden) do f:Show() end
            if callback then callback(file) end
        end)
    end)
end

function ns.Slash.snap()
    Kit.Snap(function(file)
        ns.Print("Screenshot saved as %s (in your Screenshots folder). Suggestions offer it as proof for 15 minutes.", file)
    end)
end
