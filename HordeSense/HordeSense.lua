-- HordeSense: red minimap marker + sound when a Horde player is nearby.
--
-- Blizzard does not give addons the map position of hostile players
-- (UnitPosition returns nil for anyone outside your group). So HordeSense:
--   * detects enemies through nameplates and your target/mouseover
--     (the combat log is off-limits to addons on 12.x-based clients),
--   * plays a sound and pulses a red circle over the whole minimap,
--   * for enemies whose nameplate is on screen, draws a red dot on the
--     minimap in their estimated direction (taken from where the nameplate
--     sits on screen). Distance is not available, so the dot shows the
--     direction only.

local ADDON = ...
local HS = CreateFrame("Frame", "HordeSenseFrame")

local DEFAULTS = {
    enabled = true,
    faction = "Horde",      -- faction to warn about
    sound = true,
    soundCooldown = 10,     -- seconds between sounds
    memory = 60,            -- seconds before the same player triggers a sound again
    markerSeconds = 8,      -- how long the red minimap circle stays after last sighting
}

local db
local RunTest, OpenSettings
local seen = {}         -- guid -> { name = , last = , unit = nameplate unit or nil }
local lastSound = 0
local dots = {}         -- pool of minimap dot textures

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

----------------------------------------------------------------------
-- Minimap visuals
----------------------------------------------------------------------
local CIRCLE = "Interface\\CHARACTERFRAME\\TempPortraitAlphaMask"

local overlay = CreateFrame("Frame", nil, Minimap)
overlay:SetAllPoints(Minimap)
overlay:SetFrameLevel(Minimap:GetFrameLevel() + 5)

local glow = overlay:CreateTexture(nil, "OVERLAY")
glow:SetTexture(CIRCLE)
glow:SetVertexColor(1, 0, 0)
glow:SetAllPoints(overlay)
glow:SetAlpha(0)

local function GetDot(i)
    local d = dots[i]
    if not d then
        d = overlay:CreateTexture(nil, "OVERLAY", nil, 7)
        d:SetTexture(CIRCLE)
        d:SetVertexColor(1, 0.1, 0.1)
        d:SetSize(14, 14)
        dots[i] = d
    end
    return d
end

local function HideDots(from)
    for i = from, #dots do dots[i]:Hide() end
end

-- Estimated bearing of a nameplate, relative to where the camera looks.
-- Positive = to the right. Returns nil if the plate is not visible.
local function NameplateBearing(unit)
    local plate = C_NamePlate and C_NamePlate.GetNamePlateForUnit(unit)
    if not plate or not plate:IsVisible() then return nil end
    local x = plate:GetCenter()
    if not Usable(x) then return nil end
    x = x * plate:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local half = UIParent:GetWidth() / 2
    local fov = math.rad(tonumber(GetCVar("cameraFov") or "") or 90)
    local offset = (x - half) / half -- -1 .. 1
    return math.atan(offset * math.tan(fov / 2))
end

local function PlaceDot(dot, rel)
    -- rel: bearing relative to facing, positive = right/clockwise
    local angle -- angle on the minimap, 0 = up, positive = clockwise
    if GetCVar("rotateMinimap") == "1" then
        angle = rel
    else
        local facing = GetPlayerFacing and GetPlayerFacing()
        if not Usable(facing) then return false end
        -- WoW facing: radians counter-clockwise from north
        angle = rel - facing
    end
    local r = Minimap:GetWidth() / 2 * 0.55
    dot:ClearAllPoints()
    dot:SetPoint("CENTER", Minimap, "CENTER", math.sin(angle) * r, math.cos(angle) * r)
    dot:Show()
    return true
end

local elapsedAcc, pulse = 0, 0
overlay:SetScript("OnUpdate", function(_, elapsed)
    elapsedAcc = elapsedAcc + elapsed
    pulse = pulse + elapsed
    if elapsedAcc < 0.05 then return end
    elapsedAcc = 0

    local now = GetTime()
    local active, n = false, 0
    for guid, e in pairs(seen) do
        if now - e.last <= db.markerSeconds or e.unit then
            active = true
            local plateGUID = e.unit and UnitGUID(e.unit)
            if Usable(plateGUID) and plateGUID == guid then
                local rel = NameplateBearing(e.unit)
                if rel then
                    n = n + 1
                    if not PlaceDot(GetDot(n), rel) then n = n - 1 end
                end
                e.last = now
            elseif e.fake then
                n = n + 1
                if not PlaceDot(GetDot(n), e.fake) then n = n - 1 end
            end
        end
    end
    HideDots(n + 1)

    if active and db.enabled then
        glow:SetAlpha(0.18 + 0.14 * math.sin(pulse * 6))
    else
        glow:SetAlpha(0)
    end
end)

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
        Print(("%s player nearby: |cffff5555%s|r"):format(db.faction, e.name or "?"))
    end
end

local function CheckUnit(unit, isPlate)
    if not UnitExists(unit) or not UnitIsPlayer(unit) then return end
    local faction, guid, name = UnitFactionGroup(unit), UnitGUID(unit), UnitName(unit)
    if not Usable(faction) or not Usable(guid) then return end
    if faction ~= db.faction then return end
    Alert(guid, Usable(name) and name or "?", isPlate and unit or nil)
end

HS:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 ~= ADDON then return end
        HordeSenseDB = HordeSenseDB or {}
        for k, v in pairs(DEFAULTS) do
            if HordeSenseDB[k] == nil then HordeSenseDB[k] = v end
        end
        db = HordeSenseDB
        if GetCVar("nameplateShowEnemies") ~= "1" then
            Print("Enemy nameplates are off. Turn them on (V key) so HordeSense can show directions.")
        end
    elseif event == "NAME_PLATE_UNIT_ADDED" then
        CheckUnit(arg1, true)
    elseif event == "NAME_PLATE_UNIT_REMOVED" then
        for _, e in pairs(seen) do
            if e.unit == arg1 then e.unit = nil end
        end
    elseif event == "PLAYER_TARGET_CHANGED" then
        CheckUnit("target")
    elseif event == "UPDATE_MOUSEOVER_UNIT" then
        CheckUnit("mouseover")
    end
end)

HS:RegisterEvent("ADDON_LOADED")
HS:RegisterEvent("NAME_PLATE_UNIT_ADDED")
HS:RegisterEvent("NAME_PLATE_UNIT_REMOVED")
HS:RegisterEvent("PLAYER_TARGET_CHANGED")
HS:RegisterEvent("UPDATE_MOUSEOVER_UNIT")

----------------------------------------------------------------------
-- Settings panel (Options > AddOns > HordeSense)
----------------------------------------------------------------------
RunTest = function()
    local guid = "HordeSense-Test-" .. math.random(1e6)
    lastSound = 0
    Alert(guid, "Test Orc")
    if seen[guid] then
        seen[guid].fake = math.rad(math.random(-40, 40))
        C_Timer.After(db.markerSeconds, function() seen[guid] = nil end)
    end
end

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
subtitle:SetText("Red minimap marker and a sound when an enemy-faction player is near. Turn on enemy nameplates (V) so it can show their direction.")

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
AddCheck("alliance", "Warn about Alliance players instead of Horde", -76, function(v)
    db.faction = v and "Alliance" or "Horde"
    wipe(seen)
end)

local testButton = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
testButton:SetSize(140, 24)
testButton:SetPoint("TOPLEFT", subtitle, "BOTTOMLEFT", 0, -116)
testButton:SetText("Test alert")
testButton:SetScript("OnClick", function() RunTest() end)

panel:SetScript("OnShow", function()
    if not db then return end
    checks.enabled:SetChecked(db.enabled)
    checks.sound:SetChecked(db.sound)
    checks.alliance:SetChecked(db.faction == "Alliance")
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
        Print("now warning about " .. db.faction .. " players")
    elseif cmd == "test" then
        RunTest()
    elseif cmd == "config" or cmd == "options" then
        OpenSettings()
    else
        Print("/hs on | off | sound | test | config | faction horde|alliance")
        Print(("status: %s, sound %s, watching %s"):format(
            db.enabled and "on" or "off", db.sound and "on" or "off", db.faction))
    end
end
