-- HordeSense: a counter bar + sound when Horde players are near you.
--
-- Blizzard does not let addons see where enemy players are. On WoW Forever's
-- client addons also cannot measure where an enemy nameplate sits on screen.
-- What addons *can* see is which enemy nameplates the game has loaded, which
-- covers everyone within nameplate range (up to about 41 yards, even behind
-- you). So HordeSense:
--   * watches enemy nameplates (plus your target and mouseover),
--   * plays a sound and prints the name when a new Horde player shows up,
--   * shows a small bar with how many Horde players are near and who.

local ADDON = ...
local HS = CreateFrame("Frame", "HordeSenseFrame")

local DEFAULTS = {
    enabled = true,
    faction = "Horde",      -- faction to warn about
    sound = true,
    chat = true,            -- print a chat line for each new player
    soundCooldown = 10,     -- seconds between sounds
    memory = 60,            -- seconds before the same player triggers a sound again
    linger = 8,             -- seconds a player stays counted after their nameplate goes away
    autoNameplates = true,  -- keep enemy nameplates on: they are how we see players
    hideWhenEmpty = false,  -- hide the bar when nobody is near
    locked = false,         -- bar can't be dragged
}

local db
local RunTest, OpenSettings, RunDebug
local seen = {}         -- guid -> { name, last, unit (nameplate token or nil), fake }
local lastSound = 0

-- Newer clients can hand addons "secret" values that cannot be compared or
-- used as table keys. Treat those as unknown.
local function Usable(v)
    if v == nil then return false end
    if issecretvalue and issecretvalue(v) then return false end
    return true
end

local function Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cffff3333HordeSense|r: " .. msg)
end

-- Run f safely: some unit data is locked away from addons on newer clients,
-- and touching it throws. Catch that instead of flooding the game with
-- errors, and report each distinct error once.
local reported, reportedCount = {}, 0
local function Safe(where, f, ...)
    local ok, a, b = pcall(f, ...)
    if ok then return a, b end
    local msg = tostring(a)
    if not reported[msg] and reportedCount < 5 then
        reported[msg] = true
        reportedCount = reportedCount + 1
        Print(("error in %s: %s"):format(where, msg))
    end
end

local function NameplateRange()
    return tonumber(GetCVar("nameplateMaxDistance") or "") or 41
end

----------------------------------------------------------------------
-- Who is near right now
----------------------------------------------------------------------
-- A player counts while their nameplate is loaded, and for db.linger
-- seconds after it goes away (or after you last targeted/hovered them).
local function NearbyList()
    local now, list = GetTime(), {}
    for guid, e in pairs(seen) do
        local live = false
        if e.unit then
            local g = Safe("nameplate guid", UnitGUID, e.unit)
            if Usable(g) and g == guid then
                live = true
                e.last = now
            else
                e.unit = nil
            end
        end
        if live or e.fake or now - (e.last or 0) <= db.linger then
            list[#list + 1] = { name = e.name or "?", live = live or e.fake, last = e.last or 0 }
        end
    end
    table.sort(list, function(a, b)
        if a.live ~= b.live then return a.live end
        return a.last > b.last
    end)
    return list
end

----------------------------------------------------------------------
-- Counter bar
----------------------------------------------------------------------
local bar = CreateFrame("Button", "HordeSenseBar", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
bar:SetSize(180, 24)
bar:SetPoint("TOP", Minimap, "BOTTOM", 0, -24)
bar:SetFrameStrata("MEDIUM")
bar:SetClampedToScreen(true)
bar:SetMovable(true)
bar:EnableMouse(true)
bar:RegisterForDrag("LeftButton")
bar:RegisterForClicks("RightButtonUp")

local bg = bar:CreateTexture(nil, "BACKGROUND")
bg:SetAllPoints()
local edge = bar:CreateTexture(nil, "BORDER")
edge:SetPoint("TOPLEFT", -1, 1)
edge:SetPoint("BOTTOMRIGHT", 1, -1)
edge:SetColorTexture(0, 0, 0, 0.9)
bg:SetDrawLayer("ARTWORK")

local icon = bar:CreateTexture(nil, "OVERLAY")
icon:SetSize(18, 18)
icon:SetPoint("LEFT", 4, 0)

local label = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
label:SetPoint("LEFT", icon, "RIGHT", 6, 0)
label:SetPoint("RIGHT", -6, 0)
label:SetJustifyH("LEFT")
label:SetWordWrap(false)

local function SaveBarPosition()
    local point, _, relPoint, x, y = bar:GetPoint(1)
    db.barPoint = { point, relPoint, x, y }
end

local function RestoreBarPosition()
    if db.barPoint then
        local p = db.barPoint
        bar:ClearAllPoints()
        bar:SetPoint(p[1], UIParent, p[2], p[3], p[4])
    end
end

bar:SetScript("OnDragStart", function(self)
    if db and not db.locked then self:StartMoving() end
end)
bar:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    if db then SaveBarPosition() end
end)
bar:SetScript("OnClick", function() OpenSettings() end)

bar:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    local list = NearbyList()
    GameTooltip:AddLine(("%s players near you: %d"):format(db.faction, #list), 1, 0.3, 0.3)
    for _, p in ipairs(list) do
        if p.live then
            GameTooltip:AddLine(p.name, 1, 1, 1)
        else
            GameTooltip:AddLine(p.name .. "  (just left)", 0.6, 0.6, 0.6)
        end
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(("Within nameplate range (%d yards), or targeted by you or your group. The game doesn't let addons see where they are."):format(NameplateRange()), 0.8, 0.8, 0.8, true)
    GameTooltip:AddLine(db.locked and "Right-click: settings" or "Drag to move. Right-click: settings", 0.5, 0.8, 1)
    GameTooltip:Show()
end)
bar:SetScript("OnLeave", function() GameTooltip:Hide() end)

local function UpdateBar()
    if not db or not db.enabled then bar:Hide() return end
    local list = NearbyList()
    local n = #list
    if n == 0 and db.hideWhenEmpty then bar:Hide() return end
    bar:Show()
    icon:SetTexture(db.faction == "Alliance" and "Interface\\Icons\\INV_BannerPVP_02" or "Interface\\Icons\\INV_BannerPVP_01")

    local live = 0
    for _, p in ipairs(list) do if p.live then live = live + 1 end end

    if n == 0 then
        bg:SetColorTexture(0.1, 0.1, 0.1, 0.75)
        icon:SetDesaturated(true)
        label:SetText(("|cff999999No %s near|r"):format(db.faction))
    else
        local pulse = live > 0 and (0.55 + 0.2 * math.sin(GetTime() * 5)) or 0.4
        bg:SetColorTexture(pulse, 0.05, 0.05, 0.85)
        icon:SetDesaturated(false)
        local names = {}
        for i = 1, math.min(3, n) do names[i] = list[i].name end
        local more = n > 3 and (" +" .. (n - 3)) or ""
        label:SetText(("|cffffffff%d %s:|r %s%s"):format(n, db.faction, table.concat(names, ", "), more))
    end
end

local acc = 0
HS:SetScript("OnUpdate", function(_, elapsed)
    acc = acc + elapsed
    if acc < 0.1 then return end
    acc = 0
    Safe("counter bar", UpdateBar)
end)

----------------------------------------------------------------------
-- Nameplates: keep enemy ones on, since they are how we see players.
-- CVars can only be changed out of combat.
----------------------------------------------------------------------
local function EnsureNameplates()
    if not db or not db.autoNameplates or InCombatLockdown() then return end
    if GetCVar("nameplateShowEnemies") ~= "1" then
        SetCVar("nameplateShowEnemies", "1")
    end
    -- Ask for the longest range the client allows. Retail-based clients
    -- accept up to 60 yards, Classic ones cap lower; the game clamps it.
    local dist = tonumber(GetCVar("nameplateMaxDistance") or "")
    if dist and dist < 60 then
        pcall(SetCVar, "nameplateMaxDistance", "60")
    end
end


----------------------------------------------------------------------
-- Detection
----------------------------------------------------------------------
local function Alert(guid, name, unit)
    if not db.enabled or not guid then return end
    local now = GetTime()
    local e = seen[guid]
    local isNew = not e or (now - e.last) > db.memory
    if not e then
        e = {}
        seen[guid] = e
    end
    e.name = name or e.name
    e.last = now
    if unit then e.unit = unit end

    if isNew then
        if db.sound and now - lastSound >= db.soundCooldown then
            lastSound = now
            PlaySound(SOUNDKIT and SOUNDKIT.RAID_WARNING or 8959, "Master")
        end
        if db.chat then
            Print(("%s player nearby: |cffff5555%s|r"):format(db.faction, e.name or "?"))
        end
    end
end

local function CheckUnit(unit, isPlate)
    if not UnitExists(unit) then return end
    local isPlayer = UnitIsPlayer(unit)
    if not Usable(isPlayer) or not isPlayer then return end
    local faction, guid, name = UnitFactionGroup(unit), UnitGUID(unit), UnitName(unit)
    if not Usable(faction) or not Usable(guid) then return end
    if faction ~= db.faction then return end
    Alert(guid, Usable(name) and name or "?", isPlate and unit or nil)
end

-- Rescan every nameplate a few times a second, so a player is never missed
-- because an event fired before we were ready (or not at all).
local function ScanPlates()
    if not db or not db.enabled then return end
    for i = 1, 40 do
        local unit = "nameplate" .. i
        if UnitExists(unit) then Safe("nameplate scan", CheckUnit, unit, true) end
    end
    -- Whoever your group members are targeting, however far away they are.
    if IsInRaid and IsInRaid() then
        for i = 1, 40 do
            local unit = "raid" .. i .. "target"
            if UnitExists(unit) then Safe("raid target", CheckUnit, unit) end
        end
    elseif IsInGroup and IsInGroup() then
        for i = 1, 4 do
            local unit = "party" .. i .. "target"
            if UnitExists(unit) then Safe("party target", CheckUnit, unit) end
        end
    end
    if UnitExists("focus") then Safe("focus", CheckUnit, "focus") end
    if UnitExists("targettarget") then Safe("target's target", CheckUnit, "targettarget") end
end
C_Timer.NewTicker(0.25, ScanPlates)

HS:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 ~= ADDON then return end
        HordeSenseDB = HordeSenseDB or {}
        for k, v in pairs(DEFAULTS) do
            if HordeSenseDB[k] == nil then HordeSenseDB[k] = v end
        end
        db = HordeSenseDB
        RestoreBarPosition()
    elseif event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_REGEN_ENABLED" then
        EnsureNameplates()
    elseif event == "NAME_PLATE_UNIT_ADDED" then
        Safe("nameplate", CheckUnit, arg1, true)
    elseif event == "NAME_PLATE_UNIT_REMOVED" then
        for _, e in pairs(seen) do
            if e.unit == arg1 then e.unit = nil end
        end
    elseif event == "PLAYER_TARGET_CHANGED" then
        Safe("target", CheckUnit, "target")
    elseif event == "UPDATE_MOUSEOVER_UNIT" then
        Safe("mouseover", CheckUnit, "mouseover")
    end
end)

HS:RegisterEvent("ADDON_LOADED")
HS:RegisterEvent("PLAYER_ENTERING_WORLD")
HS:RegisterEvent("PLAYER_REGEN_ENABLED")
HS:RegisterEvent("NAME_PLATE_UNIT_ADDED")
HS:RegisterEvent("NAME_PLATE_UNIT_REMOVED")
HS:RegisterEvent("PLAYER_TARGET_CHANGED")
HS:RegisterEvent("UPDATE_MOUSEOVER_UNIT")

----------------------------------------------------------------------
-- Test and debug
----------------------------------------------------------------------
RunTest = function()
    local guid = "HordeSense-Test-" .. math.random(1e6)
    lastSound = 0
    Alert(guid, "Test Orc")
    if seen[guid] then
        seen[guid].fake = true
        C_Timer.After(db.linger, function() seen[guid] = nil end)
    end
end

RunDebug = function()
    Safe("debug", function()
        local plates = 0
        for i = 1, 40 do if UnitExists("nameplate" .. i) then plates = plates + 1 end end
        Print(("nameplates=%d nearby=%d nameplateShowEnemies=%s nameplateRange=%s bar=%s"):format(
            plates, #NearbyList(), tostring(GetCVar("nameplateShowEnemies")),
            tostring(GetCVar("nameplateMaxDistance")), tostring(bar:IsShown())))
    end)
end

----------------------------------------------------------------------
-- Settings panel (Options > AddOns > HordeSense)
----------------------------------------------------------------------
local panel = CreateFrame("Frame")
panel.name = "HordeSense"
panel:Hide()

local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
title:SetPoint("TOPLEFT", 16, -16)
title:SetText("HordeSense")

local subtitle = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
subtitle:SetWidth(560)
subtitle:SetJustifyH("LEFT")
subtitle:SetText("A bar that counts enemy-faction players near you (within nameplate range, or targeted by you or your group) and a sound when a new one shows up. Drag the bar to move it.")

local checks = {}
local function AddCheck(key, label, y, onChange)
    local cb = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
    cb:SetPoint("TOPLEFT", subtitle, "BOTTOMLEFT", -2, y)
    local text = cb.Text or cb.text
    if text then text:SetText(label) end
    cb:SetScript("OnClick", function(self)
        onChange(self:GetChecked() and true or false)
    end)
    checks[key] = cb
    return cb
end

AddCheck("enabled", "Enable HordeSense", -16, function(v) db.enabled = v end)
AddCheck("sound", "Play a sound", -46, function(v) db.sound = v end)
AddCheck("chat", "Print a chat line for each new player", -76, function(v) db.chat = v end)
AddCheck("alliance", "Count Alliance players instead of Horde", -106, function(v)
    db.faction = v and "Alliance" or "Horde"
    wipe(seen)
end)
AddCheck("hideWhenEmpty", "Hide the bar when nobody is near", -136, function(v) db.hideWhenEmpty = v end)
AddCheck("locked", "Lock the bar in place", -166, function(v) db.locked = v end)
AddCheck("autoNameplates", "Keep enemy nameplates on (needed to see players)", -196, function(v)
    db.autoNameplates = v
    EnsureNameplates()
end)

local function Button(text, width, anchor, x, y, onClick)
    local b = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    b:SetWidth(width)
    b:SetHeight(24)
    b:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", x, y)
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    return b
end

local testButton = Button("Test alert", 140, subtitle, 0, -236, function() RunTest() end)
local resetButton = Button("Reset bar position", 170, testButton, 0, -10, function()
    db.barPoint = nil
    bar:ClearAllPoints()
    bar:SetPoint("TOP", Minimap, "BOTTOM", 0, -24)
end)
Button("Print debug info", 170, resetButton, 0, -10, function() RunDebug() end)

panel:SetScript("OnShow", function()
    if not db then return end
    checks.enabled:SetChecked(db.enabled)
    checks.sound:SetChecked(db.sound)
    checks.chat:SetChecked(db.chat)
    checks.alliance:SetChecked(db.faction == "Alliance")
    checks.hideWhenEmpty:SetChecked(db.hideWhenEmpty)
    checks.locked:SetChecked(db.locked)
    checks.autoNameplates:SetChecked(db.autoNameplates)
end)

local settingsCategory
if Settings and Settings.RegisterCanvasLayoutCategory then
    settingsCategory = Settings.RegisterCanvasLayoutCategory(panel, "HordeSense")
    Settings.RegisterAddOnCategory(settingsCategory)
elseif InterfaceOptions_AddCategory then
    InterfaceOptions_AddCategory(panel)
end

OpenSettings = function()
    if settingsCategory and Settings.OpenToCategory then
        Settings.OpenToCategory(settingsCategory:GetID())
    elseif InterfaceOptionsFrame_OpenToCategory then
        InterfaceOptionsFrame_OpenToCategory(panel)
        InterfaceOptionsFrame_OpenToCategory(panel)
    end
end

----------------------------------------------------------------------
-- Slash commands
----------------------------------------------------------------------
SLASH_HORDESENSE1 = "/hordesense"
SLASH_HORDESENSE2 = "/hs"
SlashCmdList.HORDESENSE = function(msg)
    local cmd, arg = (msg or ""):lower():match("^(%S*)%s*(.-)$")
    if cmd == "on" or cmd == "off" then
        db.enabled = (cmd == "on")
        Print(db.enabled and "enabled" or "disabled")
    elseif cmd == "sound" then
        db.sound = not db.sound
        Print("sound " .. (db.sound and "on" or "off"))
    elseif cmd == "faction" and (arg == "horde" or arg == "alliance") then
        db.faction = arg == "horde" and "Horde" or "Alliance"
        wipe(seen)
        Print("now counting " .. db.faction .. " players")
    elseif cmd == "test" then
        RunTest()
    elseif cmd == "debug" then
        RunDebug()
    elseif cmd == "config" or cmd == "options" then
        OpenSettings()
    else
        Print("/hs on | off | sound | test | config | debug | faction horde or alliance")
        Print(("status: %s, sound %s, counting %s"):format(
            db.enabled and "on" or "off", db.sound and "on" or "off", db.faction))
    end
end
