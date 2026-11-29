-- The alert card: a small pop-up when a flagged player joins your group or
-- invites you. Up to 5 players, then "and N more". Stays while the mouse is
-- over it; otherwise hides after settings.cardSeconds (0 = until closed).

local _, ns = ...

local Kit = ns.Kit
local Names = ns.Names

local Card = {}
ns.Card = Card

local MAX_ROWS = 5
local WIDTH = 380

local frame, rows, more, token
local unlocked = false

local TITLES = {
    group = { "Flagged player in your group", "Flagged players in your group" },
    invite = { "Group invite from a flagged player", "Group invite from a flagged player" },
    scan = { "Flagged player in your group", "Flagged players in your group" },
    test = { "Black Ledger test alert", "Black Ledger test alert" },
}

local function SavePosition()
    local point, _, relPoint, x, y = frame:GetPoint(1)
    ns.db.settings.cardPoint = { point, relPoint, x, y }
end

local function Place()
    frame:ClearAllPoints()
    local p = ns.db.settings.cardPoint
    if p then
        frame:SetPoint(p[1], UIParent, p[2], p[3], p[4])
    else
        frame:SetPoint("TOP", UIParent, "TOP", 0, -170)
    end
end

local function Build()
    frame = CreateFrame("Frame", "BlackLedgerCard", UIParent, "BackdropTemplate")
    frame:SetWidth(WIDTH)
    frame:SetFrameStrata("HIGH")
    frame:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    frame:SetBackdropColor(0.08, 0.02, 0.02, 0.92)
    frame:SetBackdropBorderColor(0.69, 0.19, 0.18, 1)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:SetMovable(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(self) if unlocked then self:StartMoving() end end)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        SavePosition()
    end)
    frame:Hide()

    local icon = frame:CreateTexture(nil, "ARTWORK")
    icon:SetSize(28, 28)
    icon:SetPoint("TOPLEFT", 10, -10)
    icon:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_8")

    frame.heading = Kit.Label(frame, "", "GameFontNormalLarge")
    frame.heading:SetPoint("LEFT", icon, "RIGHT", 8, 0)
    frame.heading:SetTextColor(1, 0.35, 0.3)

    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 0, 0)
    close:SetScript("OnClick", function() Card.Hide() end)

    rows = {}
    for i = 1, MAX_ROWS do
        local head = Kit.Label(frame, "", "GameFontHighlight")
        local reason = Kit.Label(frame, "", "GameFontHighlightSmall")
        head:SetWidth(WIDTH - 28)
        reason:SetWidth(WIDTH - 40)
        reason:SetTextColor(0.85, 0.85, 0.85)
        reason:SetWordWrap(true)
        rows[i] = { head = head, reason = reason }
    end
    more = Kit.Label(frame, "", "GameFontDisableSmall")

    frame.details = Kit.Button(frame, "Details", 90, function()
        if frame.firstKey and ns.MainWindow then ns.MainWindow.ShowEntry(frame.firstKey) end
        Card.Hide()
    end)
    frame.details:SetPoint("BOTTOMLEFT", 12, 10)

    frame.done = Kit.Button(frame, "Done", 90, function()
        unlocked = false
        Card.Hide()
    end)
    frame.done:SetPoint("BOTTOMRIGHT", -12, 10)

    frame:SetScript("OnHide", function() unlocked = false end)
end

local function Schedule(myToken)
    local seconds = ns.db.settings.cardSeconds or 20
    if seconds <= 0 or unlocked then return end
    C_Timer.After(seconds, function()
        local function Try()
            if token ~= myToken or not frame:IsShown() or unlocked then return end
            if frame:IsMouseOver() then
                C_Timer.After(2, Try)
            else
                frame:Hide()
            end
        end
        Try()
    end)
end

-- hits = { { match = m }, ... } (already sorted, most serious first)
function Card.Show(kind, hits)
    if not frame then Build() end
    Place()
    local title = TITLES[kind] or TITLES.group
    frame.heading:SetText(#hits == 1 and title[1] or title[2])

    local y = -46
    for i, row in ipairs(rows) do
        local hit = hits[i]
        if hit then
            local m = hit.match
            local e = m.entry
            local source = (m.personal and m.master) and "both lists" or (m.personal and "personal" or "master")
            row.head:SetText(("%s  |cffffffff%s|r  — %s |cff888888(%s)|r"):format(
                Kit.Sev(e.severity), Names.Join(e.first, e.surname), e.category, source))
            row.reason:SetText(e.reason)
            row.head:ClearAllPoints()
            row.head:SetPoint("TOPLEFT", 14, y)
            row.reason:ClearAllPoints()
            row.reason:SetPoint("TOPLEFT", row.head, "BOTTOMLEFT", 10, -2)
            row.head:Show()
            row.reason:Show()
            y = y - row.head:GetStringHeight() - row.reason:GetStringHeight() - 10
        else
            row.head:Hide()
            row.reason:Hide()
        end
    end
    if #hits > MAX_ROWS then
        more:SetText(("and %d more — /blackledger scan lists them all in chat"):format(#hits - MAX_ROWS))
        more:ClearAllPoints()
        more:SetPoint("TOPLEFT", 14, y)
        more:Show()
        y = y - 16
    else
        more:Hide()
    end

    frame.firstKey = hits[1] and hits[1].match.key
    frame.details:SetShown(not unlocked and frame.firstKey ~= nil and kind ~= "test")
    frame.done:SetText(unlocked and "Done moving" or "Dismiss")
    frame:SetHeight(-y + 40)
    frame:Show()

    if ns.db.settings.alertSound and not unlocked and kind ~= "test" then
        PlaySound(SOUNDKIT and SOUNDKIT.RAID_WARNING or 8959, "Master")
    end

    token = (token or 0) + 1
    Schedule(token)
end

function Card.Hide()
    if frame then frame:Hide() end
end

local SAMPLE = {
    { match = { key = "example player", master = true, entry = {
        first = "Example", surname = "Player", severity = "avoid", category = "scam",
        reason = "This is how an alert looks. Drag it where you want it." } } },
    { match = { key = "second example", personal = true, entry = {
        first = "Second", surname = "Example", severity = "watch", category = "toxic",
        reason = "A watch entry shows in yellow." } } },
}

function Card.Test()
    Card.Show("test", SAMPLE)
end

-- Shows the sample card and lets it be dragged until "Done moving".
function Card.Unlock()
    unlocked = true
    Card.Show("test", SAMPLE)
end

function Card.ResetPosition()
    ns.db.settings.cardPoint = nil
    if frame and frame:IsShown() then Place() end
end
