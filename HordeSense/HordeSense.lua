-- HordeSense: red minimap marker + sound when a Horde player is nearby.
--
-- Blizzard does not give addons the map position of hostile players
-- (UnitPosition returns nil for anyone outside your group). So HordeSense:
--   * detects enemies through nameplates and your target/mouseover
--     (the combat log is off-limits to addons on 12.x-based clients),
--   * plays a sound and prints the player's name,
--   * draws a red dot on the minimap for every enemy whose nameplate is
--     loaded. Where the client allows measuring nameplates on screen, the
--     dot points in their estimated direction; on WoW Forever it doesn't,
--     so dots sit on a ring around you and mean "near", not "there".

local ADDON = ...
local HS = CreateFrame("Frame", "HordeSenseFrame")

local DEFAULTS = {
    enabled = true,
    faction = "Horde",      -- faction to warn about
    sound = true,
    soundCooldown = 10,     -- seconds between sounds
    memory = 60,            -- seconds before the same player triggers a sound again
    markerSeconds = 8,      -- how long a dot stays after the nameplate leaves the screen
    autoNameplates = true,  -- keep enemy nameplates on so dots can be placed
}

local db
local RunTest, OpenSettings, RunDebug
local seen = {}         -- guid -> { name = , last = , unit = nameplate unit or nil }
local lastSound = 0
local autoDebugLeft = 2   -- auto-print debug info this many times per session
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

-- Run f safely: on newer clients some unit data and nameplate frames are
-- locked away from addons, and touching them throws. Catch that instead of
-- flooding the game with errors, and report each distinct error once.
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

----------------------------------------------------------------------
-- Minimap visuals
----------------------------------------------------------------------
local CIRCLE = "Interface\\CHARACTERFRAME\\TempPortraitAlphaMask"

local overlay = CreateFrame("Frame", nil, Minimap)
overlay:SetAllPoints(Minimap)
overlay:SetFrameLevel(Minimap:GetFrameLevel() + 5)

local function GetDot(i)
    local d = dots[i]
    if not d then
        -- A small frame per dot: a dark rim with a red centre, both cut to a
        -- circle by a mask (the same way Herbsense draws its round pins).
        d = CreateFrame("Frame", nil, overlay)
        d:SetSize(12, 12)
        d:SetFrameLevel(overlay:GetFrameLevel() + 1)
        local function Round(tex, inset, r, g, b)
            tex:SetPoint("TOPLEFT", inset, -inset)
            tex:SetPoint("BOTTOMRIGHT", -inset, inset)
            tex:SetColorTexture(r, g, b, 1)
            if d.CreateMaskTexture and tex.AddMaskTexture then
                local mask = d:CreateMaskTexture()
                mask:SetTexture(CIRCLE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
                mask:SetAllPoints(tex)
                tex:AddMaskTexture(mask)
            end
        end
        Round(d:CreateTexture(nil, "ARTWORK", nil, 1), 0, 0, 0, 0)
        Round(d:CreateTexture(nil, "ARTWORK", nil, 2), 2, 1, 0.1, 0.1)
        d:EnableMouse(true)
        d:SetScript("OnEnter", function(self)
            if not self.who then return end
            GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
            GameTooltip:AddLine(self.who, 1, 0.3, 0.3)
            GameTooltip:AddLine(self.hint or "", 0.8, 0.8, 0.8, true)
            GameTooltip:Show()
        end)
        d:SetScript("OnLeave", function() GameTooltip:Hide() end)
        dots[i] = d
    end
    return d
end

local function HideDots(from)
    for i = from, #dots do dots[i]:Hide() end
end

-- Estimated bearing of a nameplate, relative to where the camera looks.
-- Positive = to the right. Returns nil if the plate is not on screen.
-- WoW Forever's client refuses to let addons measure where an enemy
-- nameplate sits on screen ("Can't measure restricted regions"). The first
-- time that happens we stop asking, and dots switch to "nearby" mode.
local positionsBlocked = false
local function NameplateBearing(unit)
    if positionsBlocked then return nil end
    local plate = C_NamePlate and C_NamePlate.GetNamePlateForUnit(unit)
    if not plate or not plate:IsVisible() then return nil end
    local ok, x = pcall(plate.GetCenter, plate)
    if not ok then positionsBlocked = true return nil end
    if not Usable(x) then return nil end
    x = x * plate:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local half = UIParent:GetWidth() / 2
    local fov = math.rad(tonumber(GetCVar("cameraFov") or "") or 90)
    local offset = (x - half) / half -- -1 .. 1
    return math.atan(offset * math.tan(fov / 2))
end

local function Facing()
    local f = GetPlayerFacing and GetPlayerFacing()
    if Usable(f) then return f end
end

-- Put a dot on the minimap. worldAngle: direction from you, clockwise from
-- north. rel: direction relative to where you face (used if facing is unknown).
local function PlaceDot(dot, worldAngle, rel, alpha)
    local facing = Facing()
    local angle -- on the minimap: 0 = up, positive = clockwise
    if GetCVar("rotateMinimap") == "1" then
        if facing and worldAngle then angle = worldAngle + facing else angle = rel end
    else
        -- if the game won't tell us which way you face, fall back to
        -- "up = straight ahead"
        angle = worldAngle or rel
    end
    if not angle then return false end
    local r = Minimap:GetWidth() / 2 * 0.55
    dot:ClearAllPoints()
    dot:SetPoint("CENTER", Minimap, "CENTER", math.sin(angle) * r, math.cos(angle) * r)
    dot:SetAlpha(alpha or 1)
    dot:Show()
    return true
end

local elapsedAcc = 0
-- Each player gets a fixed slot on a small ring around your arrow, so
-- their dot doesn't jump around while they stay near.
local slots, nextSlot = {}, 0
local function SlotAngle(guid)
    if not slots[guid] then
        slots[guid] = nextSlot
        nextSlot = nextSlot + 1
    end
    -- golden-angle spacing keeps any number of dots apart
    return slots[guid] * 2.39996
end

local function UpdateDots()
    if not db or not db.enabled then HideDots(1) return end

    local now = GetTime()
    local n = 0
    for guid, e in pairs(seen) do
        local rel, live
        if e.fake then
            rel, live = e.fake, true
        elseif e.unit then
            local plateGUID = Safe("nameplate guid", UnitGUID, e.unit)
            if Usable(plateGUID) and plateGUID == guid then
                live = true
                rel = Safe("nameplate position", NameplateBearing, e.unit)
                e.last = now
            else
                e.unit = nil
            end
        end
        local dot
        if rel then
            -- direction known: point the dot that way
            local facing = Facing()
            e.angle = facing and (rel - facing) or nil
            e.seenAt = now
            n = n + 1
            dot = GetDot(n)
            if PlaceDot(dot, e.angle, rel, 1) then
                dot.hint = "Direction estimated from their nameplate."
            else
                n = n - 1
                dot = nil
            end
        elseif live or (now - (e.last or 0) <= db.markerSeconds) then
            -- direction unknown (the game hides nameplate positions): show
            -- the player as "near you" on a small ring around your arrow
            local fade = live and 1 or (0.35 + 0.5 * (1 - (now - e.last) / db.markerSeconds))
            n = n + 1
            dot = GetDot(n)
            local a = SlotAngle(guid)
            local r = Minimap:GetWidth() / 2 * 0.28
            dot:ClearAllPoints()
            dot:SetPoint("CENTER", Minimap, "CENTER", math.sin(a) * r, math.cos(a) * r)
            dot:SetAlpha(fade)
            dot:Show()
            dot.hint = live and "Within nameplate range (about 40 yards). The game doesn't let addons see which direction."
                or "Was near you a moment ago."
        end
        if dot then dot.who = e.name or "?" end
    end
    HideDots(n + 1)
end

overlay:SetScript("OnUpdate", function(_, elapsed)
    elapsedAcc = elapsedAcc + elapsed
    if elapsedAcc < 0.05 then return end
    elapsedAcc = 0
    Safe("minimap dots", UpdateDots)
end)

-- Enemy nameplates are what give HordeSense a direction, so keep them on
-- (and at their longest range). CVars can only be changed out of combat.
local function EnsureNameplates()
    if not db or not db.autoNameplates or InCombatLockdown() then return end
    if GetCVar("nameplateShowEnemies") ~= "1" then
        SetCVar("nameplateShowEnemies", "1")
    end
    local dist = tonumber(GetCVar("nameplateMaxDistance") or "")
    if dist and dist < 41 then
        SetCVar("nameplateMaxDistance", "41")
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
        Print(("%s player nearby: |cffff5555%s|r"):format(db.faction, e.name or "?"))
        if autoDebugLeft > 0 and not guid:find("^HordeSense%-Test") then
            C_Timer.After(1.5, function()
                local shown = 0
                for _, d in ipairs(dots) do if d:IsShown() then shown = shown + 1 end end
                if shown == 0 and autoDebugLeft > 0 then
                    autoDebugLeft = autoDebugLeft - 1
                    Print("no dot could be drawn for this player, debug info:")
                    RunDebug()
                end
            end)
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

-- Rescan every nameplate a few times a second, so a Horde player is never
-- missed because an event fired before we were ready (or not at all).
local function ScanPlates()
    if not db or not db.enabled then return end
    for i = 1, 40 do
        local unit = "nameplate" .. i
        if UnitExists(unit) then Safe("nameplate scan", CheckUnit, unit, true) end
    end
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

RunDebug = function()
    Safe("debug", function()
    local facing = GetPlayerFacing and GetPlayerFacing()
    local count, onScreen = 0, 0
    for _, e in pairs(seen) do
        count = count + 1
        if e.unit and NameplateBearing(e.unit) then onScreen = onScreen + 1 end
    end
    local shown = 0
    for _, d in ipairs(dots) do if d:IsShown() then shown = shown + 1 end end
    Print(("facing=%s rotateMinimap=%s nameplateShowEnemies=%s nameplateMaxDistance=%s"):format(
        Usable(facing) and ("%.2f"):format(facing) or "unavailable",
        tostring(GetCVar("rotateMinimap")), tostring(GetCVar("nameplateShowEnemies")),
        tostring(GetCVar("nameplateMaxDistance"))))
    local plates = 0
    for i = 1, 40 do if UnitExists("nameplate" .. i) then plates = plates + 1 end end
    local tf, tg = UnitFactionGroup("target"), UnitGUID("target")
    local tplate
    for i = 1, 40 do
        local g = UnitGUID("nameplate" .. i)
        if Usable(g) and Usable(tg) and g == tg then tplate = "nameplate" .. i end
    end
    Print(("nameplates=%d target: player=%s faction=%s guid=%s plate=%s bearing=%s"):format(
        plates, tostring(UnitIsPlayer("target")),
        tf == nil and "none" or (Usable(tf) and tf or "secret"),
        tg == nil and "none" or (Usable(tg) and "ok" or "secret"),
        tostring(tplate), tplate and tostring(NameplateBearing(tplate)) or "-"))
    Print(("tracked=%d onScreen=%d dotsShown=%d overlayShown=%s minimap=%dx%d"):format(
        count, onScreen, shown, tostring(overlay:IsVisible()),
        Minimap:GetWidth() or 0, Minimap:GetHeight() or 0))
    end)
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
subtitle:SetText("A red dot on the minimap and a sound for every enemy-faction player near you. Dots come from enemy nameplates, so keep those on.")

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
AddCheck("autoNameplates", "Keep enemy nameplates on (needed for the red dots)", -106, function(v)
    db.autoNameplates = v
    EnsureNameplates()
end)

local testButton = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
testButton:SetSize(140, 24)
testButton:SetPoint("TOPLEFT", subtitle, "BOTTOMLEFT", 0, -146)
testButton:SetText("Test alert")
testButton:SetScript("OnClick", function() RunTest() end)

local debugButton = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
debugButton:SetWidth(170)
debugButton:SetHeight(24)
debugButton:SetPoint("TOPLEFT", testButton, "BOTTOMLEFT", 0, -10)
debugButton:SetText("Print debug info")
debugButton:SetScript("OnClick", function() RunDebug() end)

panel:SetScript("OnShow", function()
    if not db then return end
    checks.enabled:SetChecked(db.enabled)
    checks.sound:SetChecked(db.sound)
    checks.alliance:SetChecked(db.faction == "Alliance")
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
        Print("now warning about " .. db.faction .. " players")
    elseif cmd == "test" then
        RunTest()
    elseif cmd == "debug" then
        RunDebug()
    elseif cmd == "config" or cmd == "options" then
        OpenSettings()
    else
        Print("/hs on | off | sound | test | config | debug | faction horde or alliance")
        Print(("status: %s, sound %s, watching %s"):format(
            db.enabled and "on" or "off", db.sound and "on" or "off", db.faction))
    end
end
