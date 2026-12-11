-- Settings window: sections listed on the left, the chosen one on the right
-- (layout idea from Social Diary; plain Blizzard controls). A small page in
-- Blizzard's Settings > AddOns opens it.

local _, ns = ...

local Kit = ns.Kit
local LF = ns.ListFormat
local Names = ns.Names

local SettingsUI = {}
ns.SettingsUI = SettingsUI

local f, current
local panes, navButtons = {}, {}
local controls = {}
local PANE_W = 470

local function S(key)
    return function() return ns.db.settings[key] end, function(v) ns.db.settings[key] = v end
end

--------------------------------------------------------------------------
-- Column layout helper
--------------------------------------------------------------------------

local function Column(pane)
    local c = { y = -4 }

    function c:Gap(n) self.y = self.y - (n or 10) end

    function c:Header(text)
        self:Gap(4)
        local l = Kit.Label(pane, text, "GameFontNormalLarge")
        l:SetPoint("TOPLEFT", 0, self.y)
        self.y = self.y - 26
        return l
    end

    function c:Note(text, indent)
        local l = Kit.Label(pane, text, "GameFontDisableSmall")
        l:SetPoint("TOPLEFT", indent or 4, self.y)
        l:SetWidth(PANE_W - (indent or 4))
        l:SetWordWrap(true)
        self.y = self.y - l:GetStringHeight() - 8
        return l
    end

    function c:Info(fn)
        local l = Kit.Label(pane, "", "GameFontHighlight")
        l:SetPoint("TOPLEFT", 4, self.y)
        l:SetWidth(PANE_W - 4)
        l:SetWordWrap(true)
        l.refresh = function() l:SetText(fn()) end
        controls[#controls + 1] = l
        self.y = self.y - 70
        return l
    end

    function c:Check(label, get, set, note)
        local cb = Kit.Check(pane, label, function(v)
            set(v)
            SettingsUI.Refresh()
        end)
        cb:SetPoint("TOPLEFT", 0, self.y)
        cb.refresh = function() cb:SetChecked(get() and true or false) end
        controls[#controls + 1] = cb
        self.y = self.y - 26
        if note then
            self.y = self.y + 4
            self:Note(note, 30)
        end
        return cb
    end

    function c:Choice(label, options, get, set)
        local l = Kit.Label(pane, label, "GameFontHighlight")
        l:SetPoint("TOPLEFT", 4, self.y - 4)
        local ch = Kit.Choice(pane, 170, options, set)
        ch:SetPoint("TOPLEFT", 230, self.y)
        ch.refresh = function() ch:SetValue(get()) end
        controls[#controls + 1] = ch
        self.y = self.y - 30
        return ch
    end

    function c:Number(label, min, max, get, set)
        local l = Kit.Label(pane, label, "GameFontHighlight")
        l:SetPoint("TOPLEFT", 4, self.y - 4)
        local e = Kit.Input(pane, 50, 3)
        e:SetNumeric(true)
        e:SetPoint("TOPLEFT", 236, self.y)
        local function Commit()
            local v = math.max(min, math.min(max, tonumber(e:GetText()) or get()))
            set(v)
            e:SetText(tostring(v))
        end
        e:SetScript("OnEnterPressed", function(self) Commit(); self:ClearFocus() end)
        e:SetScript("OnEditFocusLost", Commit)
        e.refresh = function() e:SetText(tostring(get())) end
        controls[#controls + 1] = e
        self.y = self.y - 30
        return e
    end

    function c:Buttons(list)
        local prev
        for _, spec in ipairs(list) do
            local b = Kit.Button(pane, spec[1], spec[2], spec[3])
            if prev then b:SetPoint("LEFT", prev, "RIGHT", 6, 0) else b:SetPoint("TOPLEFT", 2, self.y) end
            prev = b
        end
        self.y = self.y - 32
    end

    -- buttons = { { "Text", width, function(editBox) end }, ... }
    function c:InputRow(width, maxLetters, buttons)
        local e = Kit.Input(pane, width, maxLetters)
        e:SetPoint("TOPLEFT", 8, self.y)
        local prev = e
        for _, spec in ipairs(buttons) do
            local b = Kit.Button(pane, spec[1], spec[2], function() spec[3](e) end)
            b:SetPoint("LEFT", prev, "RIGHT", 6, 0)
            prev = b
        end
        self.y = self.y - 30
        return e
    end

    function c:Link(label, url)
        local l = Kit.Label(pane, label, "GameFontHighlight")
        l:SetPoint("TOPLEFT", 4, self.y - 4)
        local e = Kit.Input(pane, 340, 0)
        e:SetPoint("TOPLEFT", 120, self.y)
        e:SetText(url)
        e:SetCursorPosition(0)
        e:SetScript("OnTextChanged", function(self, userInput) if userInput then self:SetText(url) self:HighlightText() end end)
        e:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
        self.y = self.y - 30
    end

    return c
end

--------------------------------------------------------------------------
-- Sections
--------------------------------------------------------------------------

local function Count(t)
    local n = 0
    for _ in pairs(t) do n = n + 1 end
    return n
end

local SECTIONS = {
    { key = "alerts", label = "Alerts", build = function(c)
        c:Header("Alerts")
        c:Check("Pop-up card when a flagged player joins your group", S("alertGroup"))
        c:Check("Warn when a flagged player invites you", S("alertInvite"))
        c:Note("Black Ledger never declines invites or blocks anyone; it only warns.", 30)
        c:Check("Tag whispers from flagged players", S("alertWhisper"))
        c:Check("Play a sound with the card", S("alertSound"))
        c:Gap(4)
        c:Number("Card stays for (seconds, 0 = until closed)", 0, 300, S("cardSeconds"))
        c:Choice("Alert for", {
            { value = "watch", text = "Watch and Avoid" },
            { value = "avoid", text = "Avoid only" },
        }, S("minSeverity"))
        c:Header("Muted categories")
        c:Note("No alerts for these. Tooltips and the lists still show them.")
        for _, cat in ipairs(LF.CATEGORIES) do
            c:Check("Mute " .. cat,
                function() return ns.db.settings.mutedCategories[cat] end,
                function(v) ns.db.settings.mutedCategories[cat] = v or nil end)
        end
        c:Gap(6)
        c:Buttons({
            { "Move the card", 120, function() ns.Card.Unlock() end },
            { "Reset position", 110, function() ns.Card.ResetPosition() end },
            { "Test alert", 90, function() ns.Card.Test() end },
            { "Scan group", 90, function() ns.Group.Scan(true) end },
        })
    end },

    { key = "interface", label = "Interface", build = function(c)
        c:Header("Tooltips")
        c:Check("Add Black Ledger lines to player tooltips", S("alertTooltip"))
        c:Check("Show which list, who added them and when", S("tooltipDetails"))
        c:Header("Minimap")
        local get, set = S("minimap")
        c:Check("Show the minimap button", get, function(v) set(v); ns.MinimapButton.Update() end)
        c:Note("Black Ledger is also in the addon compartment (the button by the minimap): left-click opens the window, right-click opens these settings.")
        c:Header("Raid marker")
        local skullGet, skullSet = S("autoSkull")
        c:Check("Put a skull on the most serious flagged player when they join", skullGet, skullSet,
            "Off by default. In a raid this needs leader or assist.")
    end },

    { key = "recording", label = "Recording", build = function(c)
        c:Header("Chat evidence")
        local evGet, evSet = S("evidence")
        c:Check("Remember recent chat from players around you", evGet, evSet,
            "Used only to offer chat lines as proof when you make a suggestion. You pick which lines go in the post; nothing is shared otherwise.")
        c:Number("Lines kept per player", 5, 100, S("evidenceLines"))
        c:Header("What to record")
        local T = ns.db.settings.evidenceTypes
        local function Type(label, key)
            c:Check(label, function() return T[key] end, function(v) T[key] = v end)
        end
        Type("Say and yell", "say")
        Type("Party, raid and instance chat", "party")
        Type("Whispers (theirs and yours)", "whisper")
        Type("Guild and officer chat", "guild")
        Type("Emotes", "emote")
        Type("Public channels (General, Trade, ...)", "channel")
        Type("Loot and roll lines of group members", "loot")
        Type("Trades (who and what, when both accept)", "trade")
        c:Header("Keeping it")
        local get = S("evidenceKeep")
        c:Check("Keep it across /reload and logout (24 hours)", get, function(v) ns.Evidence.SetKeep(v) end,
            "Off: forgotten when you log out or reload. On: saved in your SavedVariables for a day, so evidence survives a reload, but other players' chat sits on your disk until then.")
        c:Info(function() return ("Recorded right now: %s."):format(ns.Plural(ns.Evidence.Count(), "line")) end)
        c.y = c.y + 44
        c:Buttons({ { "Clear recorded chat", 150, function() ns.Evidence.Clear(); SettingsUI.Refresh() end } })
    end },

    { key = "lists", label = "Lists & data", build = function(c)
        c:Header("Lists")
        c:Info(function()
            local db = ns.db
            local master = db.master.version > 0
                and ("Master list: |cffffffffv%d|r from %s, %s%s."):format(db.master.version, db.master.date or "?",
                    ns.Plural(Count(db.master.entries), "player"),
                    db.master.importedAt and (", imported " .. date("%Y-%m-%d %H:%M", db.master.importedAt)) or "")
                or "Master list: not imported yet."
            local pending, accepted = 0, 0
            for _, s in ipairs(db.suggestions) do
                if s.status == "pending" then pending = pending + 1 elseif s.status == "accepted" then accepted = accepted + 1 end
            end
            local entries = Count(db.master.entries) + Count(db.personal)
            local kb = math.ceil((entries * 160 + #db.suggestions * 1500 + (db.evidence and ns.Evidence.Count() * 110 or 0)) / 1024)
            return master .. "\n" .. ("Your list: %s.\nYour suggestions: %d pending, %d accepted, %d total.\nAbout %d KB on disk.")
                :format(ns.Plural(Count(db.personal), "player"), pending, accepted, #db.suggestions, kb)
        end)
        c:Gap(4)
        c:Buttons({
            { "Import / Export", 130, function() ns.ImportUI.Show() end },
            { "Export my list", 120, function() ns.Slash.export() end },
        })
        c:Header("New versions")
        local syncGet, syncSet = S("syncVersion")
        c:Check("Tell my guild and group which master version I have, and tell me when a newer one is out", syncGet, syncSet,
            "Only the version number is sent, never your own flags. Lists come from GitHub, or from your curator (see Curator). Needed for the curator to work.")
        c:Header("Delete")
        c:Buttons({
            { "Clear master list", 130, function()
                Kit.Confirm("Clear the master list? You can import it again from GitHub any time.", function()
                    ns.db.master = { version = 0, entries = {} }
                    ns.Match.Rebuild()
                    SettingsUI.Refresh()
                end)
            end },
            { "Delete my list", 120, function()
                Kit.Confirm("Delete your whole personal list? Export it first if you want a copy. This can't be undone.", function()
                    wipe(ns.db.personal)
                    ns.Match.Rebuild()
                    SettingsUI.Refresh()
                end)
            end },
            { "Clear suggestions", 130, function()
                Kit.Confirm("Forget all your suggestions (pending ones too)?", function()
                    wipe(ns.db.suggestions)
                    ns.Fire("SUGGESTIONS_CHANGED")
                    SettingsUI.Refresh()
                end)
            end },
        })
        c:Gap(6)
        c:Note("Everything Black Ledger keeps is stored only on this computer, in WTF\\Account\\...\\SavedVariables\\BlackLedger.lua. Your flags, suggestions and recorded chat are never sent anywhere. What is shared: your master list version number (see New versions), and your imported master list if guild members chose you as their curator.")
    end },

    { key = "curator", label = "Curator", build = function(c)
        c:Header("Your curator")
        c:Note("Your curator is the one player whose master lists you accept in game. When they have a newer list, Black Ledger fetches it and asks whether to import it. Nothing is imported without your click.")
        c:Note("Lists only arrive over guild chat, so your curator must be in your guild. Nobody else can send you a list, and you never pass one on.")
        c:Info(function()
            local key, name = ns.Sync.Curator()
            if not name then
                return "No curator set. Type their name below, or right-click them in game and choose |cffffffffSet as my curator|r."
            end
            local inGuild = ns.Sync.InGuild(key)
            local where = inGuild == true and "|cff55dd55in your guild|r"
                or inGuild == false and "|cffff5555not in your guild: their lists won't reach you|r"
                or "|cff999999guild roster not loaded yet|r"
            return ("Your curator: |cffffffff%s|r (%s)"):format(name, where)
        end)
        c.y = c.y + 40
        c:InputRow(200, 60, {
            { "Set", 70, function(e)
                local name, err = ns.Sync.SetCurator(e:GetText())
                if name then
                    e:SetText("")
                    e:ClearFocus()
                else
                    ns.Print("|cffff5555%s|r", err)
                end
            end },
            { "Clear", 70, function() ns.Sync.SetCurator(nil) end },
        })
        c:Note("first name and surname, e.g. Isharith Nightwalker", 8)
        c:Buttons({ { "Ask my curator now", 150, function()
            local ok, err = ns.Sync.AskCurator()
            if not ok then ns.Print(err) end
        end } })
        c:Note("Setting a curator asks them right away. Use this to ask again, for example after you pressed Not now.", 4)

        c:Header("Being a curator")
        c:Check("Send my master list to guild members who chose me as their curator", S("shareMaster"),
            "Only when they ask, at most once every two minutes, and only over guild chat. It is the master list you imported, never your own flags.")
    end },

    { key = "about", label = "About", build = function(c)
        c:Header("Black Ledger " .. ns.version)
        c:Note("A soft blacklist for WoW Forever. Black Ledger warns you about flagged players: in tooltips, when they join your group, invite you or whisper you. It never blocks, declines or hides anything.")
        c:Note("The master list is maintained by the guild's curator on GitHub. To update it, open the raw link below, select all, copy, and paste it into Import / Export.")
        c:Gap(4)
        c:Link("GitHub", ns.LINKS.repo)
        c:Link("Master list", ns.LINKS.master)
        c:Gap(4)
        c:Note(("Suggestions go to |cffffffff%s|r on Discord. Use \"Suggest for master…\" on a player in your list, or right-click a player."):format(ns.LINKS.channel))
        c:Note("Names on Forever are first name + surname. A flag always needs both, because first names alone are not unique.")
    end },
}

--------------------------------------------------------------------------
-- Window
--------------------------------------------------------------------------

function SettingsUI.Refresh()
    if not f or not f:IsShown() then return end
    for _, ctl in ipairs(controls) do ctl.refresh() end
end

local function Select(key)
    current = key
    for k, pane in pairs(panes) do pane:SetShown(k == key) end
    for k, b in pairs(navButtons) do
        if k == key then b:LockHighlight() else b:UnlockHighlight() end
    end
    SettingsUI.Refresh()
end

local function Build()
    f = Kit.Window("BlackLedgerSettingsFrame", 720, 640, "|cffb0302fBlack Ledger|r — Settings")

    local nav = Kit.Box(f)
    nav:SetPoint("TOPLEFT", 20, -50)
    nav:SetPoint("BOTTOMLEFT", 20, 20)
    nav:SetWidth(170)

    for i, sec in ipairs(SECTIONS) do
        local b = Kit.Button(nav, sec.label, 150, function() Select(sec.key) end)
        b:SetPoint("TOPLEFT", 10, -10 - (i - 1) * 28)
        navButtons[sec.key] = b

        local pane = CreateFrame("Frame", nil, f)
        pane:SetPoint("TOPLEFT", nav, "TOPRIGHT", 20, -8)
        pane:SetPoint("BOTTOMRIGHT", -20, 20)
        pane:Hide()
        sec.build(Column(pane))
        panes[sec.key] = pane
    end

    f:SetScript("OnShow", SettingsUI.Refresh)
    Select("alerts")
end

function SettingsUI.Show(section)
    if not f then Build() end
    f:Show()
    if section then Select(section) else SettingsUI.Refresh() end
end

function ns.Slash.settings(rest)
    SettingsUI.Show(rest ~= "" and rest or nil)
end

ns.Listen("LISTS_CHANGED", SettingsUI.Refresh)
ns.Listen("CURATOR_CHANGED", SettingsUI.Refresh)
ns.On("GUILD_ROSTER_UPDATE", function() SettingsUI.Refresh() end)

-- Blizzard Settings > AddOns: a small page that opens this window.
ns.On("PLAYER_LOGIN", function()
    if not (Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory) then return end
    local sign = CreateFrame("Frame")
    local title = Kit.Label(sign, "Black Ledger", "GameFontHighlightLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    local text = Kit.Label(sign, "Black Ledger's settings have their own window.", "GameFontHighlight")
    text:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -12)
    local open = Kit.Button(sign, "Open Black Ledger settings", 180, function()
        if SettingsPanel and SettingsPanel:IsShown() then
            if HideUIPanel then HideUIPanel(SettingsPanel) else SettingsPanel:Hide() end
        end
        SettingsUI.Show()
    end)
    open:SetPoint("TOPLEFT", text, "BOTTOMLEFT", 0, -14)
    local category = Settings.RegisterCanvasLayoutCategory(sign, "Black Ledger")
    Settings.RegisterAddOnCategory(category)
end)
