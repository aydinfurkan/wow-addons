local ADDON, ns = ...
local HS = ns.HS
local db
ns.OnDB(function(d) db = d end)
local ApplyBackground, ApplyPartyDrivers, ApplyScale, DEFAULTS, Print, RestoreBarPosition, SetSize, UpdateBar = ns.ApplyBackground, ns.ApplyPartyDrivers, ns.ApplyScale, ns.DEFAULTS, ns.Print, ns.RestoreBarPosition, ns.SetSize, ns.UpdateBar

----------------------------------------------------------------------
-- Settings panel (Options > AddOns > HordeSense)
----------------------------------------------------------------------
-- The page the game shows (Options > AddOns > HordeSense). Everything sits
-- on a scrolling child, so the page works at any window size.
local page = CreateFrame("Frame")
page.name = "HordeSense"
page:Hide()

-- Smooth mouse-wheel scrolling for the settings pages: each wheel notch
-- moves a target, and the page glides there (eased) instead of jumping.
function HS.SmoothScroll(sf, step)
    step = step or 70
    sf:EnableMouseWheel(true)
    sf:SetScript("OnMouseWheel", function(self, delta)
        local range = self:GetVerticalScrollRange() or 0
        local from = self.glideTo or self:GetVerticalScroll() or 0
        self.glideTo = math.max(0, math.min(range, from - delta * step))
    end)
    sf:SetScript("OnUpdate", function(self, elapsed)
        local to = self.glideTo
        if not to then return end
        local cur = self:GetVerticalScroll() or 0
        local d = to - cur
        if math.abs(d) < 0.5 then
            self:SetVerticalScroll(to)
            self.glideTo = nil
        else
            self:SetVerticalScroll(cur + d * math.min(1, elapsed * 12))
        end
    end)
    -- dragging the scroll bar takes over from a glide in progress
    local bar = sf.ScrollBar or (sf:GetName() and _G[sf:GetName() .. "ScrollBar"])
    if type(bar) == "table" and bar.HookScript then
        pcall(bar.HookScript, bar, "OnMouseDown", function() sf.glideTo = nil end)
    end
end

local scroll = CreateFrame("ScrollFrame", "HordeSenseOptionsScroll", page, "UIPanelScrollFrameTemplate")
scroll:SetPoint("TOPLEFT", 0, -4)
scroll:SetPoint("BOTTOMRIGHT", -28, 4)
HS.SmoothScroll(scroll)
local panel = CreateFrame("Frame", nil, scroll)
panel:SetSize(600, 800)
scroll:SetScrollChild(panel)

local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
title:SetPoint("TOPLEFT", 16, -12)
title:SetText("HordeSense")

local subtitle = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
subtitle:SetWidth(560)
subtitle:SetJustifyH("LEFT")
subtitle:SetText("")

-- Layout cursor: each Header/AddCheck/Dropdown goes below the last one.
-- Layout (UX pass): short labels, one row per alert (switch, sound, test), and the reset buttons at the
-- bottom, away from the everyday switches.
local Y = -14
local function Header(text)
    if Y < -14 then Y = Y - 18 end
    local h = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    h:SetPoint("TOPLEFT", subtitle, "BOTTOMLEFT", 0, Y)
    h:SetText(text)
    local line = panel:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(1, 0.82, 0, 0.25)
    line:SetHeight(1)
    line:SetPoint("LEFT", h, "RIGHT", 8, 0)
    line:SetWidth(560 - 8 - (h:GetStringWidth() or 60))
    Y = Y - 20
end

local checks = {}
-- x: put it in the right-hand column, on the same line as the last one
local function AddCheck(key, label, onChange, x)
    if x then Y = Y + 26 end
    local cb = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
    cb:SetPoint("TOPLEFT", subtitle, "BOTTOMLEFT", (x or 0) - 2, Y)
    local text = cb.Text or cb.text
    if text then text:SetText(label) end
    cb:SetScript("OnClick", function(self)
        onChange(self:GetChecked() and true or false)
    end)
    checks[key] = cb
    Y = Y - 26
    return cb
end
local function Button(text, width, anchor, x, y, onClick)
    local b = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    b:SetWidth(width)
    b:SetHeight(24)
    b:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", x, y)
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    return b
end

-- Dropdowns: the game's modern dropdown, or a click-to-cycle button on
-- clients without it (the same way Herbsense does it).
-- at = { x, y, width }: placed on an existing line, with no label
local refreshers = {}
local function Dropdown(text, choices, get, set, at)
    local y = at and at[2] or (Y - 6)
    local x, w = at and at[1] or 120, at and at[3] or 170
    if not at then
        Y = Y - 32
        local lbl = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        lbl:SetPoint("TOPLEFT", subtitle, "BOTTOMLEFT", 2, y)
        lbl:SetText(text)
    end
    local function NameOf(v)
        for _, c in ipairs(choices) do if c[1] == v then return c[2] end end
        return choices[1][2]
    end
    local ShowText = function() end
    local okDD, dd = pcall(CreateFrame, "DropdownButton", nil, panel, "WowStyle1DropdownTemplate")
    if okDD and dd and dd.SetupMenu and pcall(dd.SetupMenu, dd, function(_, root)
            for _, c in ipairs(choices) do
                root:CreateRadio(c[2], function(v) return get() == v end, function(v) set(v); ShowText() end, c[1])
            end
        end) then
        dd:SetPoint("TOPLEFT", subtitle, "BOTTOMLEFT", x, y + 4)
        dd:SetWidth(w)
        ShowText = function()
            if dd.GenerateMenu then pcall(dd.GenerateMenu, dd) end
            local name = NameOf(get())
            if dd.OverrideText then pcall(dd.OverrideText, dd, name)
            elseif dd.SetText then pcall(dd.SetText, dd, name) end
        end
        refreshers[#refreshers + 1] = ShowText
        return dd
    end
    if okDD and dd then dd:Hide() end
    local b = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    b:SetSize(w, 22)
    b:SetPoint("TOPLEFT", subtitle, "BOTTOMLEFT", x, y + 4)
    b:SetScript("OnClick", function(self)
        local i = 1
        for n, c in ipairs(choices) do if c[1] == get() then i = n end end
        i = i % #choices + 1
        set(choices[i][1])
        self:SetText(choices[i][2])
    end)
    refreshers[#refreshers + 1] = function() b:SetText(NameOf(get())) end
    return b
end

-- Sizes are the counter's height in pixels (it is 26 px tall at scale 1).
local BAR_HEIGHT = 26
local SIZES = {}
for _, px in ipairs({ 20, 24, 26, 30, 34, 40, 48, 56 }) do
    SIZES[#SIZES + 1] = { px, px .. " px" }
end
-- Alert sounds (game sound kits that exist on classic-era clients)
local SOUNDS = {
    { 8959, "Raid warning" }, { 8960, "Ready check" }, { 8459, "PvP queue pop" },
    { 3081, "Whisper" }, { 3175, "Map ping" }, { 6674, "Bell toll" }, { 0, "None" },
}
local BOX_TYPES = { { 1, "Count only" }, { 3, "Full list" } }
local ICON_CHOICES = {
    { "logo", "HordeSense logo" }, { "banner", "Faction banner" }, { "skull", "Skull" },
    { "eye", "Eye" }, { "swords", "Crossed swords" }, { "none", "None" },
}
local BG_CHOICES = {
    { "dark", "Dark" }, { "tooltip", "Tooltip" }, { "stone", "Stone" },
    { "marble", "Marble" }, { "none", "None" },
}

-- One alert per line: its switch, its sound and a button to try it.
-- Each row sits on its own faint strip so the switch, sound and Test
-- read as one group; the sound picker greys out while the alert is off.
function HS.AlertRow(key, label, soundKey, soundDefault, test)
    local y = Y
    local strip = panel:CreateTexture(nil, "BACKGROUND")
    strip:SetPoint("TOPLEFT", subtitle, "BOTTOMLEFT", -6, y + 2)
    strip:SetSize(462, 30)
    strip:SetColorTexture(1, 1, 1, 0.05)
    local dd
    local function Sync()
        if not dd then return end
        local on = db and db[key] and true or false
        if dd.SetEnabled then pcall(dd.SetEnabled, dd, on) end
        dd:SetAlpha(on and 1 or 0.4)
    end
    AddCheck(key, label, function(v) db[key] = v Sync() end)
    dd = Dropdown(nil, SOUNDS,
        function() return db and (db[soundKey] or soundDefault) end,
        function(v) if db then db[soundKey] = v; if v ~= 0 then PlaySound(v, "Master") end end end,
        { 215, y - 4, 150 })
    Button("Test", 70, subtitle, 380, y - 2, test)
    refreshers[#refreshers + 1] = Sync
    Y = Y - 8
end

-- General
Header("General")
AddCheck("enabled", "Enable HordeSense", function(v) db.enabled = v ApplyPartyDrivers() end)
AddCheck("locked", "Lock the counter in place", function(v) db.locked = v end, 290)
AddCheck("hideEmpty", "Hide when nobody is near", function(v) db.hideEmpty = v UpdateBar() end)
local function HideWhere(key)
    return function(v) db[key] = v ApplyPartyDrivers() UpdateBar() end
end
AddCheck("hideInstance", "Hide in dungeons and raids", HideWhere("hideInstance"), 290)
AddCheck("hideTown", "Hide in towns and inns", HideWhere("hideTown"))

-- Alerts
Header("Alerts")
do
    local h = panel:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    h:SetPoint("TOPLEFT", subtitle, "BOTTOMLEFT", 219, Y + 4)
    h:SetText("Sound")
    Y = Y - 8
end
HS.AlertRow("sound", "New Horde player nearby", "soundId", 8959, function() ns.RunTest() end)
HS.AlertRow("targetBanner", "A Horde player targets me", "targetSoundId", 8959, function() HS.RunTargetedTest() end)
HS.AlertRow("kosAlert", "Blacklisted player nearby", "kosSoundId", 8459, function() HS.RunKosTest() end)
HS.AlertRow("partyAlert", "Party spots a Horde player", "partyAlertSoundId", 6674, function() HS.RunSharedTest() end)
AddCheck("targetEye", "Show an eye on players targeting me", function(v)
    db.targetEye = v
    UpdateBar()
end)

-- Group
Header("Group")
AddCheck("share", "Share sightings with my party or raid", function(v)
    db.share = v
    db.showShared = v
end)
AddCheck("partyTargets", "Show who my group targets", function(v)
    db.partyTargets = v
    ApplyPartyDrivers()
end)
AddCheck("plateCount", "Targeted count on nameplates", function(v) db.plateCount = v end, 290)
Button("Test party sighting", 160, subtitle, 0, Y - 2, function() HS.RunSharedTest() end)
Y = Y - 30

-- Blacklist and history: their own pages
Header("Blacklist and history")
Button("Open blacklist", 160, subtitle, 0, Y - 2, function() if HS.OpenBlacklist then HS.OpenBlacklist() end end)
Button("Open history", 160, subtitle, 170, Y - 2, function() if HS.OpenHistory then HS.OpenHistory() end end)
Y = Y - 30

-- Graveyard (Graveyard.lua)
Header("Graveyard")
AddCheck("gyTrack", "Count my kills and deaths for the graveyard", function(v) db.gyTrack = v end)
AddCheck("lbShare", "Share my kills and deaths on the leaderboard", function(v) db.lbShare = v end)
AddCheck("lbGlobal", "Realm-wide leaderboard (uses a hidden chat channel)",
    function(v) if HS.LB then HS.LB.SetGlobal(v) else db.lbGlobal = v end end)
Button("Open graveyard", 160, subtitle, 0, Y - 2, function() if HS.OpenGraveyard then HS.OpenGraveyard(true) end end)
Button("Open leaderboard", 160, subtitle, 170, Y - 2, function() if HS.OpenLeaderboard then HS.OpenLeaderboard(true) end end)
Y = Y - 30

-- Appearance
Header("Appearance")
Dropdown("Box type", BOX_TYPES,
    function() return db and ((db.boxType == 1) and 1 or 3) end,
    function(v) if db then db.boxType = v; ApplyPartyDrivers(); UpdateBar() end end)
Dropdown("Counter size", SIZES,
    function()
        if not db then return nil end
        local cur, best, bestDiff = (db.scale or 1) * BAR_HEIGHT, BAR_HEIGHT, math.huge
        for _, c in ipairs(SIZES) do
            local d = math.abs(c[1] - cur)
            if d < bestDiff then best, bestDiff = c[1], d end
        end
        return best
    end,
    function(px) if db then SetSize(px / BAR_HEIGHT) end end)

Dropdown("Counter icon", ICON_CHOICES,
    function() return db and db.icon end,
    function(v) if db then db.icon = v; UpdateBar() end end)
Dropdown("Background", BG_CHOICES,
    function() return db and (db.background or "dark") end,
    function(v) if db then db.background = v; ApplyBackground(); UpdateBar() end end)
-- players who left stay at the bottom of the list for this long
Dropdown("Recently seen", {
        { 0, "Off" }, { 15, "15 seconds" }, { 30, "30 seconds" }, { 60, "1 minute" },
        { 120, "2 minutes" }, { 300, "5 minutes" },
    },
    function() return db and (db.recentTime or 30) end,
    function(v) if db then db.recentTime = v; UpdateBar() end end)

-- Animations: two columns
Header("Animations")
AddCheck("flash", "Flash on a new player", function(v) db.flash = v end)
AddCheck("pop", "Pop the number when it goes up", function(v) db.pop = v end, 290)
AddCheck("fadeIn", "Slide new rows in", function(v) db.fadeIn = v end)
AddCheck("lowPulse", "Pulse rows under 25% health", function(v) db.lowPulse = v end, 290)
AddCheck("shake", "Shake at 10+ levels above me", function(v) db.shake = v end)
AddCheck("breathe", "Breathing background", function(v) db.breathe = v end, 290)

-- Reset: last on the page, away from everyday settings
Header("Reset")
Button("Reset counter position", 180, subtitle, 0, Y - 2, function()
    if InCombatLockdown() then return end
    db.barPoint = nil
    db.scale = DEFAULTS.scale
    ApplyScale()
    RestoreBarPosition()
    ns.PlacePartyFrame()
end)
-- every setting back to the defaults (the counter keeps its place; the
-- blacklist and history stay)
Button("Reset all settings", 180, subtitle, 190, Y - 2, function()
    if InCombatLockdown() then Print("can't reset settings in combat") return end
    for k, v in pairs(DEFAULTS) do db[k] = v end
    ApplyScale()
    ApplyBackground()
    ApplyPartyDrivers()
    UpdateBar()
    local onShow = page:GetScript("OnShow")
    if onShow then onShow(page) end
    Print("settings reset to defaults (your blacklist and history are kept)")
end)
Y = Y - 34
-- tall enough for everything, so the scroll bar reaches the buttons
panel:SetHeight(-Y + 120)

page:SetScript("OnShow", function()
    if not db then return end
    for key, cb in pairs(checks) do cb:SetChecked(db[key] and true or false) end
    for _, f in ipairs(refreshers) do f() end
end)

-- Fill in the dropdowns' current choice once saved settings are loaded.
local refreshAtLogin = CreateFrame("Frame")
refreshAtLogin:RegisterEvent("PLAYER_LOGIN")
refreshAtLogin:SetScript("OnEvent", function()
    for _, f in ipairs(refreshers) do pcall(f) end
end)

if Settings and Settings.RegisterCanvasLayoutCategory then
    ns.settingsCategory = Settings.RegisterCanvasLayoutCategory(page, "HordeSense")
    Settings.RegisterAddOnCategory(ns.settingsCategory)
elseif InterfaceOptions_AddCategory then
    InterfaceOptions_AddCategory(page)
end

ns.OpenSettings = function()
    if ns.settingsCategory and Settings.OpenToCategory then
        Settings.OpenToCategory(ns.settingsCategory:GetID())
    elseif InterfaceOptionsFrame_OpenToCategory then
        InterfaceOptionsFrame_OpenToCategory(page)
        InterfaceOptionsFrame_OpenToCategory(page)
    end
end
