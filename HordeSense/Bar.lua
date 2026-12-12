local ADDON, ns = ...
local HS = ns.HS
local db
ns.OnDB(function(d) db = d end)
local MyNames, NearbyList, RemoteList, RemoteNames, Safe, Usable, remote, seen = ns.MyNames, ns.NearbyList, ns.RemoteList, ns.RemoteNames, ns.Safe, ns.Usable, ns.remote, ns.seen

-- the counter's animation state
local shakeOn = false
local shaken = false     -- the number is currently off its spot from a shake
local labelFont
local popAt, lastAlive = -10, 0
ns.flashAt = -10
local animRows = {}  -- every list row, for the fade-in and low-health pulse
local threatR, threatG, threatB  -- colour of the number while Horde are near
local labelX = 28  -- where the number starts inside the counter
local placedX = labelX  -- where the number was last put
local ThreatColor

----------------------------------------------------------------------
-- Counter bar
----------------------------------------------------------------------
local bar = CreateFrame("Button", "HordeSenseBar", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
bar:SetSize(70, 26)
bar:SetPoint("TOP", Minimap, "BOTTOM", 0, -24)
bar:SetFrameStrata("MEDIUM")
bar:SetClampedToScreen(true)
bar:SetMovable(true)
-- HordeSense keeps the counter's spot itself (db.barPoint). Dragging a named
-- frame would also make the game save it in its own layout file and put it
-- back after addons load; the two copies could disagree and the counter
-- jumped. Only ours counts.
if bar.SetDontSavePosition then pcall(bar.SetDontSavePosition, bar, true) end
local function NotUserPlaced()
    if bar.SetUserPlaced then pcall(bar.SetUserPlaced, bar, false) end
end
bar:EnableMouse(true)
bar:RegisterForDrag("LeftButton")
bar:RegisterForClicks("LeftButtonUp", "RightButtonUp")

-- Rounded corners come from the tooltip border; without backdrop support
-- (very old clients) fall back to a plain square.
local ROUND = {
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
}
-- Design 7B: the counter sits on a dark panel (the "Background" setting)
-- with a thin red line on top, green when nobody is near.
local topLine = bar:CreateTexture(nil, "OVERLAY")
topLine:SetHeight(2)
topLine:SetPoint("TOPLEFT", 4, -3)
topLine:SetPoint("TOPRIGHT", -4, -3)
topLine:Hide() -- removed on request; the number colour shows the state

local icon = bar:CreateTexture(nil, "OVERLAY")
icon:SetSize(18, 18)
icon:SetPoint("LEFT", 4, 0)

local label = bar:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
label:SetPoint("LEFT", bar, "LEFT", labelX, 0)
label:SetJustifyH("LEFT")

local subLabel = bar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
subLabel:SetPoint("LEFT", label, "RIGHT", 6, -1)
subLabel:SetTextColor(0.67, 0.67, 0.67)

local guildLabel = bar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
guildLabel:SetPoint("LEFT", subLabel, "RIGHT", 4, 0)
guildLabel:SetTextColor(1, 0.67, 0.2)

-- Eye at the right end of the counter: how many enemy players target me
-- right now.
HS.eyeText = bar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
HS.eyeText:SetPoint("RIGHT", bar, "RIGHT", -6, 0)
HS.eyeText:SetTextColor(1, 0.25, 0.2)
HS.eyeIcon = bar:CreateTexture(nil, "OVERLAY")
HS.eyeIcon:SetSize(20, 14)
HS.eyeIcon:SetTexture("Interface\\AddOns\\HordeSense\\Eye")
HS.eyeIcon:SetTexCoord(0.02, 0.98, 0.14, 0.84)
HS.eyeIcon:SetPoint("RIGHT", HS.eyeText, "LEFT", -2, 0)
HS.eyeIcon:Hide()
HS.eyeText:Hide()
HS.eyeShown = 0
HS.targetedCount = 0
-- Shows or hides the eye (only touching it when the count changes) and
-- returns the width it needs on the counter.
function HS.EyeLayout()
    local n = (db.targetEye and HS.targetedCount) or 0
    if n ~= HS.eyeShown then
        HS.eyeShown = n
        HS.eyeText:SetText(n)
        HS.eyeIcon:SetShown(n > 0)
        HS.eyeText:SetShown(n > 0)
    end
    if n == 0 then return 0 end
    return HS.eyeText:GetStringWidth() + 20 + 2 + 8
end

-- Keep the counter anchored by its top centre, so it grows evenly and the
-- party buttons below it stay put when the number changes width.
local function SaveBarPosition()
    local cx, top = bar:GetCenter(), bar:GetTop()
    if not cx or not top then return end
    bar:ClearAllPoints()
    bar:SetPoint("TOP", UIParent, "BOTTOMLEFT", cx, top)
    db.barPoint = { "TOP", "BOTTOMLEFT", cx, top }
end

-- Default spot: the top of the screen, left of the minimap (the author's
-- own layout), in the counter's units at the default 30 px size. The
-- counter is clamped to the screen, so smaller screens keep it in view.
HS.DEFAULT_BAR_POINT = { "TOP", "BOTTOMLEFT", 1430.93, 921.40 }
local function RestoreBarPosition()
    local p = db.barPoint or HS.DEFAULT_BAR_POINT
    NotUserPlaced()
    bar:ClearAllPoints()
    bar:SetPoint(p[1], UIParent, p[2], p[3], p[4])
end

bar:SetScript("OnDragStart", function(self)
    if db and not db.locked and not InCombatLockdown() then self:StartMoving() end
end)
bar:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    NotUserPlaced()
    if db then SaveBarPosition() end
    if ns.PlacePartyFrame then ns.PlacePartyFrame() end
end)
-- right-click: settings; shift + left-click: the graveyard; ctrl + left-click: the leaderboard
bar:SetScript("OnClick", function(_, button)
    if button == "LeftButton" then
        if IsShiftKeyDown() and HS.OpenGraveyard then HS.OpenGraveyard()
        elseif IsControlKeyDown and IsControlKeyDown() and HS.OpenLeaderboard then HS.OpenLeaderboard() end
        return
    end
    ns.OpenSettings()
end)

bar:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    local list = NearbyList()
    GameTooltip:AddLine(("%s players near you: %d"):format(db.faction, lastAlive), 1, 0.3, 0.3)
    for _, p in ipairs(list) do
        local d = p.details
        if d then
            local c = d.color
            local parts = {}
            if d.level then parts[#parts + 1] = d.level > 0 and ("Level " .. d.level) or "Level ??" end
            if d.race then parts[#parts + 1] = d.race end
            if d.class then parts[#parts + 1] = d.class end
            -- the game's titled name ("Sergeant Gorzak") only when it carries the
            -- whole name; else the full name itself
            local shown = (d.full and d.full:find(p.name, 1, true)) and d.full or p.name
            GameTooltip:AddDoubleLine((HS.IsKos(p.name) and HS.KOS_ICON or "") .. shown, table.concat(parts, " "),
                1, 1, 1, c and c.r or 0.8, c and c.g or 0.8, c and c.b or 0.8)
        else
            GameTooltip:AddLine((HS.IsKos(p.name) and HS.KOS_ICON or "") .. p.name, 1, 1, 1)
        end
    end
    -- group sightings, leaving out players I can see myself
    local mine, lines = MyNames(), {}
    for _, r in ipairs(RemoteList(true)) do
        local names = {}
        for _, nm in ipairs(r.names) do if not mine:has(nm) then names[#names + 1] = HS.SharedLabel(r, nm) end end
        if #names > 0 then
            lines[#lines + 1] = ("%s  (seen by %s%s)"):format(table.concat(names, ", "), r.sender,
                r.here and "" or ", another zone: not counted")
        end
    end
    if #lines > 0 then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Spotted by your group:", 1, 0.6, 0.2)
        for _, l in ipairs(lines) do GameTooltip:AddLine(l, 1, 0.85, 0.6, true) end
    end
    if db.showShared and HS.UserList then
        local users = HS.UserList()
        GameTooltip:AddLine(" ")
        if #users > 0 then
            GameTooltip:AddLine(("Sharing with you (%d): %s"):format(#users, table.concat(users, ", ")),
                0.6, 1, 0.6, true)
        else
            GameTooltip:AddLine("Nobody in your group is sharing with you yet", 0.6, 0.6, 0.6, true)
        end
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(db.locked and "Right-click: settings" or "Drag to move. Right-click: settings", 0.5, 0.8, 1)
    GameTooltip:AddLine("Shift + left-click: graveyard", 0.5, 0.8, 1)
    GameTooltip:AddLine("Ctrl + left-click: leaderboard", 0.5, 0.8, 1)
    GameTooltip:Show()
end)
bar:SetScript("OnLeave", function() GameTooltip:Hide() end)

local ICONS = {
    logo = "Interface\\AddOns\\HordeSense\\Icon",
    skull = "Interface\\TargetingFrame\\UI-TargetingFrame-Skull",
    eye = "Interface\\Icons\\Ability_EyeOfTheOwl",
    swords = "Interface\\Icons\\Ability_DualWield",
}
local function IconPath()
    if db.icon == "none" then return nil end
    if db.icon == "banner" or not ICONS[db.icon] then
        return db.faction == "Alliance" and "Interface\\Icons\\INV_BannerPVP_02" or "Interface\\Icons\\INV_BannerPVP_01"
    end
    return ICONS[db.icon]
end

-- Level colours like the game uses (grey, green, yellow, orange, red
-- compared to your own level).
local function Hex(r, g, b)
    return ("|cff%02x%02x%02x"):format(math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5))
end
-- Colour strings are rebuilt a lot (every row, every update), so keep them:
-- per colour table (class colours never change) and per level (the level
-- colours change only when you level up, which clears the cache).
local HEX_RED, HEX_WHITE = Hex(1, 0.1, 0.1), Hex(1, 1, 1)
local colorHex = setmetatable({}, { __mode = "k" })
local function ColorHex(c)
    local h = colorHex[c]
    if not h then h = Hex(c.r, c.g, c.b) colorHex[c] = h end
    return h
end
local levelHex = {}
local function LevelHex(level)
    if not Usable(level) or level <= 0 then return HEX_RED end
    local h = levelHex[level]
    if h then return h end
    local f = GetCreatureDifficultyColor or GetQuestDifficultyColor
    local ok, c = pcall(f or error, level)
    h = (ok and c) and Hex(c.r, c.g, c.b) or HEX_WHITE
    levelHex[level] = h
    return h
end
local function LevelText(level)
    return (Usable(level) and level > 0) and tostring(level) or "??"
end

-- Rows under the counter for box types 2 and 3. They sit below the
-- target rows (type 3), which the game doesn't let us move in combat.
ns.partyRowsShown = 0
local targetedGUIDs, targetedNames = {}, {} -- enemies shown as target rows

-- One row of the box 3 list (design 5C): a target-count badge, level and
-- name, class on the right, and the row itself is a health bar.
local ROW_W = 210   -- wide enough for a first name and a surname
ns.ROW_W = ROW_W
ns.clickDebug = false
local function ClickReport(self, button, down)
    if not ns.clickDebug then return end
    local unit = self:GetAttribute("unit")
    local function Val(v) if not Usable(v) then return "secret/nil" end return tostring(v) end
    local tname = UnitName("target")
    DEFAULT_CHAT_FRAME:AddMessage(("|cffff3333HordeSense|r click %s %s down=%s type=%s unit=%s exists=%s name=%s -> target now %s"):format(
        self:GetName() or "?", tostring(button), tostring(down), Val(self:GetAttribute("type")), Val(unit),
        unit and Val(UnitExists(unit)) or "-", unit and Val(UnitName(unit)) or "-", Val(tname)))
end

local function Gradient(tex, r1, g1, b1, a1, r2, g2, b2, a2)
    tex:SetColorTexture(1, 1, 1, 1)
    if CreateColor and tex.SetGradient and pcall(tex.SetGradient, tex, "HORIZONTAL",
        CreateColor(r1, g1, b1, a1), CreateColor(r2, g2, b2, a2)) then return end
    if tex.SetGradientAlpha and pcall(tex.SetGradientAlpha, tex, "HORIZONTAL", r1, g1, b1, a1, r2, g2, b2, a2) then return end
    tex:SetColorTexture(r1, g1, b1, a1)
end

local CIRCLE_MASK = "Interface\\CHARACTERFRAME\\TempPortraitAlphaMask"
local function Round(owner, tex)
    if not owner.CreateMaskTexture or not tex.AddMaskTexture then return end
    pcall(function()
        local m = owner:CreateMaskTexture()
        m:SetTexture(CIRCLE_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        m:SetAllPoints(tex)
        tex:AddMaskTexture(m)
    end)
end

local CLASS_ICONS = "Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES"

-- One row (design 7B): class icon, name in class colour, a red badge with
-- how many of your group target them, the level on the right, and the row
-- itself is a soft health bar.
local function MakeRow(r)
    animRows[#animRows + 1] = r
    r.fadeAt, r.fadeOutAt, r.lowPulse, r.slide = false, false, false, 0
    -- secure buttons stay protected for life; check once, not every frame
    r.protected = r.IsProtected and r:IsProtected() or false
    r.alpha, r.pulsing = 1, false
    if r.HasScript and r:HasScript("PostClick") then r:HookScript("PostClick", ClickReport) end
    r.bg = r:CreateTexture(nil, "BACKGROUND")
    r.bg:SetAllPoints()
    r.bg:SetColorTexture(1, 1, 1, 0.05)
    r.fill = r:CreateTexture(nil, "ARTWORK")
    r.fill:SetPoint("TOPLEFT")
    r.fill:SetPoint("BOTTOMLEFT")
    r.fill:SetWidth(ROW_W)
    r.cls = r:CreateTexture(nil, "OVERLAY")
    r.cls:SetSize(15, 15)
    r.cls:SetPoint("LEFT", 3, 0)
    Round(r, r.cls)
    r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.text:SetPoint("LEFT", r.cls, "RIGHT", 5, 0)
    r.text:SetJustifyH("LEFT")
    r.text:SetWordWrap(false)
    r.badge = r:CreateTexture(nil, "OVERLAY")
    r.badge:SetSize(14, 14)
    r.badge:SetPoint("LEFT", r.text, "RIGHT", 4, 0)
    r.badge:SetColorTexture(0.88, 0.21, 0.17, 1)
    Round(r, r.badge)
    r.badgeText = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.badgeText:SetPoint("CENTER", r.badge, "CENTER", 0, 0)
    r.right = r:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    r.right:SetPoint("RIGHT", -6, 0)
    r.right:SetJustifyH("RIGHT")
    -- "P" tag on rows that come from a party/raid member
    r.src = r:CreateTexture(nil, "OVERLAY")
    r.src:SetSize(14, 14)
    -- a fixed column, so the tags line up whatever the level/time text is
    r.src:SetPoint("RIGHT", r, "RIGHT", -42, 0)
    r.src:SetColorTexture(1, 0.6, 0.2, 1)
    Round(r, r.src)
    r.srcText = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.srcText:SetPoint("CENTER", r.src, "CENTER", 0, 0)
    r.srcText:SetTextColor(0, 0, 0)
    r.src:Hide()
    r.srcText:Hide()
    -- eye after the name: this player is targeting me
    r.eye = r:CreateTexture(nil, "OVERLAY")
    r.eye:SetSize(17, 12)
    r.eye:SetTexture("Interface\\AddOns\\HordeSense\\Eye")
    r.eye:SetTexCoord(0.02, 0.98, 0.14, 0.84)
    r.eye:Hide()
end

-- Show the row's eye when that player targets me, placed after the name
-- (or after the red group badge). Only touches the row when that changes.
function HS.RowEye(r, guid)
    local on = (db.targetEye and guid and HS.IsTargetingMe and HS.IsTargetingMe(guid)) and true or false
    local anchor = r.badge:IsShown() and r.badge or r.text
    if on == r.eyeOn and anchor == r.eyeAnchor then return end
    r.eyeOn, r.eyeAnchor = on, anchor
    r.eye:ClearAllPoints()
    r.eye:SetPoint("LEFT", anchor, "RIGHT", 4, 0)
    r.eye:SetShown(on)
end

local SKULL = "|TInterface\\TargetingFrame\\UI-TargetingFrame-Skull:12:12|t"
local function StyleRow(r, count, level, name, color, classTag, pct, enemy, dead)
    -- Rows are re-styled on every update; most of the time nothing about
    -- them changed, so compare with what the row already shows and stop.
    if not Usable(level) then level = nil end
    if not Usable(classTag) then classTag = nil end
    dead, enemy = dead and true or false, enemy and true or false
    local kos = HS.IsKos(name)
    local fillW = pct and math.floor(ROW_W * pct + 0.5) or -1
    r.lowPulse = (not dead) and pct and pct < 0.25
    if r.sName == name and r.sLevel == level and r.sColor == color and r.sClass == classTag
        and r.sFill == fillW and r.sEnemy == enemy and r.sDead == dead and r.sCount == count
        and r.sKos == kos then
        return
    end
    r.sName, r.sLevel, r.sColor, r.sClass = name, level, color, classTag
    r.sFill, r.sEnemy, r.sDead, r.sCount, r.sKos = fillW, enemy, dead, count, kos
    local coords = classTag and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[classTag]
    if coords then
        r.cls:SetTexture(CLASS_ICONS)
        r.cls:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
        r.cls:SetAlpha(1)
    else
        r.cls:SetAlpha(0)
    end
    local hex = color and ColorHex(color) or "|cffffffff"
    if dead then hex = "|cff777777" end
    r.cls:SetDesaturated(dead and true or false)
    r.text:SetWidth(0)
    r.text:SetText((kos and HS.KOS_ICON or "") .. hex .. (name or "?") .. "|r")
    r.text:SetWidth(math.min(r.text:GetStringWidth() + 1, ROW_W - 86))
    r.badge:SetShown(count > 0)
    r.badgeText:SetText(count > 0 and count or "")
    r.right:SetText(dead and SKULL or (LevelHex(level) .. LevelText(level) .. "|r"))
    if dead then
        r.fill:SetWidth(1)
        r.fill:SetColorTexture(0, 0, 0, 0)
        return
    end
    r.fill:SetWidth(math.max(1, ROW_W * (pct or 1)))
    if enemy then
        Gradient(r.fill, 0.70, 0.13, 0.10, pct and 0.6 or 0.25, 1, 0.35, 0.24, pct and 0.25 or 0.1)
    else
        -- pets, mobs and other non-Horde targets: light grey
        Gradient(r.fill, 0.6, 0.6, 0.6, pct and 0.45 or 0.2, 0.8, 0.8, 0.8, pct and 0.2 or 0.08)
    end
end

local function HealthPct(unit)
    if not unit then return nil end
    local okH, hp = pcall(UnitHealth, unit)
    local okM, hpMax = pcall(UnitHealthMax, unit)
    if okH and okM and Usable(hp) and Usable(hpMax) and hpMax > 0 then
        return math.max(0, math.min(1, hp / hpMax))
    end
end
-- When the game hides health numbers from addons (secret values, e.g. in
-- combat), a StatusBar can still show them: it takes the hidden values
-- directly. Used only when HealthPct can't read the numbers.
function HS.LiveHealth(r, unit, pct, dead)
    if pct or dead or not unit then
        if r.hp and r.hp:IsShown() then r.hp:Hide() r.fill:Show() end
        return
    end
    if not r.hp then
        r.hp = CreateFrame("StatusBar", nil, r)
        r.hp:SetAllPoints()
        -- one level below the row, so the name, icon and level draw on top
        r.hp:SetFrameLevel(math.max(0, r:GetFrameLevel() - 1))
        r.hp:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
        r.hp:SetStatusBarColor(0.8, 0.2, 0.14, 0.5)
    end
    local ok = pcall(function()
        r.hp:SetMinMaxValues(0, UnitHealthMax(unit))
        r.hp:SetValue(UnitHealth(unit))
    end)
    r.hp:SetShown(ok)
    -- the normal fill would draw full width under it (no number to size it)
    r.fill:SetShown(not ok)
end
local detail = CreateFrame("Frame", nil, bar)
detail:SetPoint("TOP", bar, "BOTTOM", 0, -3)
local detailBg = detail:CreateTexture(nil, "BACKGROUND")
detailBg:SetAllPoints()
detailBg:SetColorTexture(0.03, 0.02, 0.02, 0.86)
local detailEdge = detail:CreateTexture(nil, "BACKGROUND", nil, -1)
detailEdge:SetPoint("TOPLEFT", -1, 1)
detailEdge:SetPoint("BOTTOMRIGHT", 1, -1)
detailEdge:SetColorTexture(0.3, 0.3, 0.3, 0.9)
detail:Hide()

-- Rounded panel behind the list (box types 2 and 3). Its look is the
-- "Background" setting.
local BACKGROUNDS = {
    dark = { "Interface\\Buttons\\WHITE8X8", 0.07, 0.06, 0.07, 0.94 },
    tooltip = { "Interface\\Tooltips\\UI-Tooltip-Background", 0.1, 0.1, 0.12, 0.95 },
    stone = { "Interface\\FrameGeneral\\UI-Background-Rock", 1, 1, 1, 1 },
    marble = { "Interface\\FrameGeneral\\UI-Background-Marble", 1, 1, 1, 1 },
}
local listBack = CreateFrame("Frame", nil, bar, BackdropTemplateMixin and "BackdropTemplate" or nil)
listBack:SetFrameStrata("LOW")
listBack:Hide()
local flashGlow = listBack:CreateTexture(nil, "ARTWORK")
flashGlow:SetPoint("TOPLEFT", 3, -3)
flashGlow:SetPoint("BOTTOMRIGHT", -3, 3)
flashGlow:SetColorTexture(1, 0.12, 0.08, 1)
flashGlow:SetAlpha(0)
local function ApplyBackground()
    if not listBack.SetBackdrop then return end
    local b = BACKGROUNDS[db and db.background or "dark"]
    if not b then listBack:SetBackdrop(nil) return end
    listBack:SetBackdrop({ bgFile = b[1], edgeFile = ROUND.edgeFile, edgeSize = 12, tile = b[1] ~= ROUND.bgFile,
        tileSize = 64, insets = ROUND.insets })
    listBack:SetBackdropColor(b[2], b[3], b[4], b[5])
    listBack:SetBackdropBorderColor(0.22, 0.2, 0.22, 1)
end

local items = {}
local function Item(i)
    local it = items[i]
    if not it then
        it = CreateFrame("Frame", nil, detail)
        it.bg = it:CreateTexture(nil, "ARTWORK")
        it.bg:SetAllPoints()
        it.sq = it:CreateTexture(nil, "OVERLAY")
        it.sq:SetSize(9, 9)
        it.sq:SetPoint("LEFT", 0, 0)
        it.fs = it:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        it.fs:SetJustifyH("LEFT")
        it.fs:SetWordWrap(false)
        items[i] = it
    end
    it:Show()
    return it
end

-- Type 2: one chip per level, lowest first, like 15, 20 (2), 30, 32.
local function LayoutLevels(list)
    local counts, levels = {}, {}
    for _, p in ipairs(list) do
        local l = p.details and Usable(p.details.level) and p.details.level or 0
        if not counts[l] then counts[l] = 0 levels[#levels + 1] = l end
        counts[l] = counts[l] + 1
    end
    table.sort(levels, function(a, b)
        if a <= 0 then return false elseif b <= 0 then return true end
        return a < b
    end)
    local x, y, maxW, rowH, used = 0, 0, 170, 16, 0
    for i, l in ipairs(levels) do
        local it = Item(i)
        it.sq:Hide()
        it.bg:Show()
        it.bg:SetColorTexture(0, 0, 0, 1)
        it.fs:ClearAllPoints()
        it.fs:SetPoint("CENTER", 0, 0)
        it.fs:SetText(LevelHex(l) .. LevelText(l) .. "|r" .. (counts[l] > 1 and ("|cffdddddd (" .. counts[l] .. ")|r") or ""))
        local w = it.fs:GetStringWidth() + 10
        if x > 0 and x + w > maxW then x = 0 y = y + rowH + 3 end
        it:SetSize(w, rowH)
        it:ClearAllPoints()
        it:SetPoint("TOPLEFT", detail, "TOPLEFT", 6 + x, -5 - y)
        x = x + w + 4
        if x > used then used = x end
        items.n = i
    end
    return used - 4 + 12, y + rowH + 10
end

-- Type 3 (design 5C): the target rows sit on top (see below); here go
-- the rest of the nearby players, one health bar row each.
--
-- These rows are clickable too: each is a secure button that targets the
-- player's nameplate (WoW Forever blocks targeting enemies by name). The
-- game only lets addons set that up out of combat, so in combat each row
-- keeps its nameplate. Players who show up during combat, or who have no
-- nameplate, get a plain (not clickable) row below.
-- WoW Forever turned out to block addons from targeting enemy players
-- (by name, nameplate or party target, even from a typed /target), so no
-- clickable rows are made: every row is information only.
local ROSTER_MAX = 0
local rosterFrame = CreateFrame("Frame", "HordeSenseRoster", UIParent)
rosterFrame:SetSize(ROW_W, ROSTER_MAX * 20)
rosterFrame:SetPoint("TOP", UIParent, "CENTER", 0, -300)
local clickRows = {}
for i = 1, ROSTER_MAX do
    local r = CreateFrame("Button", "HordeSenseRow" .. i, rosterFrame, "SecureActionButtonTemplate")
    r:SetSize(ROW_W, 18)
    r:SetPoint("TOP", rosterFrame, "TOP", 0, -(i - 1) * 20)
    r:RegisterForClicks("AnyUp", "AnyDown")
    r:SetAttribute("type", "target")
    MakeRow(r)
    local hl = r:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.15)
    r:Hide()
    clickRows[i] = r
end

local rows = {}   -- plain rows for players seen during combat
local clickShown = 0
-- Players who just left move to a "Recently seen" section at the bottom
-- of the list, dimmed, for db.recentTime seconds.
local shownBefore, leaving, appearAt = {}, {}, {}
function HS.RecentSecs() return (db and tonumber(db.recentTime)) or 0 end
-- recent rows stay at one dimmed opacity until they are removed
HS.RECENT_ALPHA = 0.55
HS.RECENT_MAX = 10   -- at most this many recently seen rows (newest first)
HS.RECENT_HDR = 16   -- height of the "Recently seen" heading
-- rows shown last update, or recently seen ones: the list still has
-- something to draw (or to move to recently seen) even with nobody near
function HS.ListPending()
    return next(leaving) or next(shownBefore) or (HS.sharedBefore and next(HS.sharedBefore))
end
function HS.ByLeftAt(a, b) return a.t > b.t end

local function Lv(p) local l = p.details and p.details.level return (Usable(l) and l > 0) and l or 999 end
local function AliveThenHighest(a, b)
    if a.dead ~= b.dead then return not a.dead end
    return Lv(a) > Lv(b)
end
-- scratch tables, emptied and refilled on each update instead of new ones
local rest, present, withPlate, extra, byUnit, used = {}, {}, {}, {}, {}, {}
local shownIdx, prevShown, prevIdx = {}, {}, {}
local NO_DETAILS = {}

-- a target row carries this name (the fallback when the GUID is hidden;
-- the surname may be hidden with it)
local function TargetedName(name)
    if targetedNames[name] then return true end
    for n in pairs(targetedNames) do
        if ns.SameName(n, name) then return true end
    end
    return false
end

-- a surname read late: the row stays the same player's
ns.renameHooks[#ns.renameHooks + 1] = function(old, new)
    local MoveKey = ns.MoveKey
    MoveKey(shownBefore, old, new) MoveKey(shownIdx, old, new)
    MoveKey(leaving, old, new) MoveKey(appearAt, old, new)
end

local function LayoutRoster(list)
    table.sort(list, AliveThenHighest)
    wipe(rest)
    for _, p in ipairs(list) do
        if not ((p.guid and targetedGUIDs[p.guid]) or TargetedName(p.name)) then rest[#rest + 1] = p end
    end
    local now = GetTime()
    wipe(present)
    -- players the group targets sit in the target rows up top: still near
    local presentSet = ns.NewNameSet()
    for _, p in ipairs(list) do present[p.name] = true presentSet:add(p.name) end
    local recentFor = HS.RecentSecs()
    if recentFor > 0 then
        for name, op in pairs(shownBefore) do
            if not present[name] and not leaving[name] then leaving[name] = { p = op, i = shownIdx[name], t = now } end
        end
    end
    -- the fade-in belongs to the player, not the row: rows get reused
    -- when the list re-sorts, which must not replay the animation (nor
    -- does a nameplate that blinks off and on for a moment)
    for _, p in ipairs(rest) do
        if not shownBefore[p.name] and not (leaving[p.name] and now - leaving[p.name].t < 0.5) then
            appearAt[p.name] = now
        end
    end
    for name in pairs(appearAt) do
        if not present[name] and now - appearAt[name] > 1 then appearAt[name] = nil end
    end
    -- swap in last update's (emptied) tables rather than making new ones
    shownBefore, prevShown = prevShown, shownBefore
    shownIdx, prevIdx = prevIdx, shownIdx
    wipe(shownBefore)
    wipe(shownIdx)
    for i, p in ipairs(rest) do shownBefore[p.name] = p shownIdx[p.name] = i end
    for name, l in pairs(leaving) do
        if present[name] or now - l.t > recentFor then leaving[name] = nil end
    end

    local function Style(r, p)
        local d = p.details or NO_DETAILS
        r.hsName = p.name
        r.fadeOutAt = p.leavingAt or false
        r.fadeAt = (not p.leavingAt) and appearAt[p.name] or false
        local pct = p.unit and HealthPct(p.unit) or p.hp
        -- recently seen: grey bar, the level, then how long ago on the right
        StyleRow(r, 0, d.level, p.name, d.color, d.classTag, pct, not p.leavingAt, p.dead)
        HS.LiveHealth(r, p.unit, pct, p.dead)
        if p.leavingAt then
            local ago = math.floor(now - p.leavingAt)
            r.right:SetText((p.dead and SKULL or (LevelHex(d.level) .. LevelText(d.level) .. "|r"))
                .. "  |cff999999" .. (ago < 60 and (ago .. "s") or (math.floor(ago / 60) .. "m")) .. "|r")
            r.sLevel = false   -- so StyleRow puts the level back when the row is reused
        end
        HS.RowEye(r, (not p.leavingAt) and p.guid or nil)
        if r.src and r.srcShown ~= (p.src or false) then
            r.srcShown = p.src or false
            r.src:SetShown(p.src and true or false)
            r.srcText:SetShown(p.src and true or false)
            r.srcText:SetText(p.src or "")
        end
    end

    wipe(extra)
    if not InCombatLockdown() then
        -- Out of combat: give each clickable row a player.
        local cx, bottom = bar:GetCenter(), bar:GetBottom()
        if cx and bottom then
            rosterFrame:ClearAllPoints()
            rosterFrame:SetPoint("TOP", UIParent, "BOTTOMLEFT", cx, bottom - 3 - ns.partyRowsShown * 20)
        end
        clickShown = 0
        wipe(withPlate)
        for _, p in ipairs(rest) do
            if p.unit then withPlate[#withPlate + 1] = p else extra[#extra + 1] = p end
        end
        for i, r in ipairs(clickRows) do
            local p = withPlate[i]
            if p then
                clickShown = i
                if r.assigned ~= p.unit then
                    r.assigned = p.unit
                    r:SetAttribute("unit", p.unit)
                end
                Style(r, p)
                r:SetAlpha(1)
                r:Show()
            else
                r.assigned = nil
                r:Hide()
            end
        end
        for i = ROSTER_MAX + 1, #withPlate do extra[#extra + 1] = withPlate[i] end
    else
        -- In combat: each row keeps its nameplate and shows whoever is on
        -- it now (that is who a click targets); faded if nobody is.
        wipe(byUnit)
        wipe(used)
        for _, p in ipairs(rest) do if p.unit then byUnit[p.unit] = p end end
        for i = 1, clickShown do
            local r = clickRows[i]
            local p = r.assigned and byUnit[r.assigned]
            if p then
                used[p] = true
                Style(r, p)
                r:SetAlpha(1)
            else
                r:SetAlpha(0.3)
            end
        end
        for _, p in ipairs(rest) do
            if not used[p] then extra[#extra + 1] = p end
        end
    end

    -- group sightings ("+N") get a row too, after the ones I see
    -- myself, with an orange name and whatever level/health was shared
    ns.EachNewShared(MyNames(), function(sr, nm)
        local st = sr.stats and sr.stats[nm] or NO_DETAILS
        extra[#extra + 1] = { name = nm, shared = true, src = sr.src,
            details = { level = st.level, color = HS.SHARED_COLOR, classTag = st.classTag },
            hp = st.hp and st.hp / 100, dead = st.hp == 0 }
    end)
    -- group sightings that stopped being reported move to recently seen
    -- too (keeping their orange name and "P" tag)
    local sharedNow, sharedBefore = HS.sharedPrev or {}, HS.sharedBefore or {}
    wipe(sharedNow)
    for _, p in ipairs(extra) do if p.shared then sharedNow[p.name] = p end end
    if recentFor > 0 then
        for name, op in pairs(sharedBefore) do
            if not sharedNow[name] and not presentSet:has(name) and not leaving[name] then
                leaving[name] = { p = op, t = now }
            end
        end
    end
    HS.sharedBefore, HS.sharedPrev = sharedNow, sharedBefore

    -- recently seen, newest first, at the very bottom under a heading;
    -- not anyone who is shown above again (e.g. as a group sighting)
    local firstRecent = #extra + 1
    local recent = HS.recentScratch or {}
    HS.recentScratch = recent
    wipe(recent)
    wipe(used)
    -- (a group sighting may carry the first name alone: the same player)
    local usedSet = ns.NewNameSet()
    for _, p in ipairs(extra) do usedSet:add(p.name) end
    for name, l in pairs(leaving) do
        if usedSet:has(name) then leaving[name] = nil else recent[#recent + 1] = l end
    end
    table.sort(recent, HS.ByLeftAt)
    for i = 1, math.min(#recent, HS.RECENT_MAX) do
        local l = recent[i]
        if not l.row then
            l.row = {}
            for k, v in pairs(l.p) do l.row[k] = v end
            l.row.unit, l.row.leavingAt = nil, l.t
        end
        extra[#extra + 1] = l.row
    end
    local hdr = (#extra >= firstRecent) and HS.RECENT_HDR or 0
    HS.recentShown = #extra - firstRecent + 1
    if not HS.recentLabel then
        HS.recentLabel = detail:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        HS.recentLabel:SetText("RECENTLY SEEN")
    end
    HS.recentLabel:ClearAllPoints()
    HS.recentLabel:SetPoint("BOTTOMLEFT", detail, "TOPLEFT", 4, -(clickShown + firstRecent - 1) * 20 - hdr + 2)
    HS.recentLabel:SetShown(hdr > 0)

    -- plain rows go below the clickable ones
    for n, p in ipairs(extra) do
        local r = rows[n]
        if not r then
            r = CreateFrame("Frame", nil, detail)
            r:SetSize(ROW_W, 18)
            MakeRow(r)
            HS.RowMenu(r)
            rows[n] = r
        end
        Style(r, p)
        local y = -(clickShown + n - 1) * 20 - (n >= firstRecent and hdr or 0)
        if r.y ~= y then
            r.y = y
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", detail, "TOPLEFT", 0, y)
        end
        r:Show()
    end
    for i = #extra + 1, #rows do rows[i]:Hide() end
    return ROW_W, math.max(1, (clickShown + #extra) * 20 - 2 + hdr), #extra
end

local function HideClickRows()
    if InCombatLockdown() then return end
    for _, r in ipairs(clickRows) do r.assigned = nil r:Hide() end
    clickShown = 0
end

-- Number colour: see ThreatColor.
ThreatColor = function(list)
    -- the number takes the game's level colour of the highest-level enemy
    -- (grey, green, yellow, orange, red); shake at +10 or unknown level
    local me = UnitLevel("player")
    local top
    for _, p in ipairs(list) do
        if not p.dead then
            local l = p.details and p.details.level
            l = (Usable(l) and l > 0) and l or 999
            if not top or l > top then top = l end
        end
    end
    if not top then return 1, 1, 1, false end
    local shake = top == 999 or (Usable(me) and top - me >= 10)
    if top == 999 then return 1, 0.1, 0.1, shake end
    local f = GetCreatureDifficultyColor or GetQuestDifficultyColor
    local ok, c = pcall(f or error, top)
    if ok and c then return c.r, c.g, c.b, shake end
    return 1, 1, 1, shake
end

-- Box types: 1 icon and number; 2 adds level chips; 3 adds a roster of
-- levels and classes, plus the clickable target rows. Red when Horde are
-- near, green when not, a small orange "+N" for group sightings.
-- last sizes and icon set, so unchanged ones aren't set again every update
local shownIcon, iconGrey = false, nil
local detailW, detailH, detailBelow, backW, backH, barWidth
local function UpdateBar()
    -- paused, or a box with no list: nothing to fade out
    if not HS.On() or db.boxType == 1 then
        wipe(leaving) wipe(shownBefore)
        if HS.sharedBefore then wipe(HS.sharedBefore) end
    end
    if not HS.On() then bar:Hide() HideClickRows() return end
    local list = NearbyList()
    local total, far = #list, RemoteNames()
    local n = 0
    for _, p in ipairs(list) do if not p.dead then n = n + 1 end end
    -- what my group sees counts too ("+N" says how many of them)
    local threat = {}
    for i, p in ipairs(list) do threat[i] = p end
    n = n + HS.AddShared(threat)
    if n > lastAlive then popAt = GetTime() end
    lastAlive = n
    -- "Hide when 0": nobody near, shared or targeted by the group
    if db.hideEmpty and n == 0 and far == 0 and ns.partyRowsShown == 0 then
        bar:Hide()
        return
    end
    bar:Show()
    local kind = (db.boxType == 1) and 1 or 3   -- "count and levels" was removed
    local path = IconPath()
    if path ~= shownIcon or (n == 0) ~= iconGrey then
        shownIcon, iconGrey = path, (n == 0)
        icon:SetTexture(path)
        icon:SetDesaturated(n == 0)
        icon:SetWidth(path and 18 or 0.1)
        icon:SetAlpha(path and 1 or 0)
    end
    if n > 0 then
        local r, g, b
        r, g, b, shakeOn = ThreatColor(threat)
        shakeOn = shakeOn and db.shake
        threatR, threatG, threatB = r, g, b
        label:SetTextColor(r, g, b)
    else
        shakeOn = false
        threatR = nil
        label:SetTextColor(0.48, 0.88, 0.56)
    end
    -- the chosen box type keeps its look, even at 0
    label:SetText(n)
    subLabel:SetText(kind > 1 and (db.faction:upper() .. " NEARBY") or "")
    guildLabel:SetText(far > 0 and ("+" .. far) or "")
    local eyeW = HS.EyeLayout()
    local barW = (path and 36 or 18) + label:GetStringWidth()
        + (kind > 1 and (subLabel:GetStringWidth() + 6) or 0)
        + (far > 0 and (guildLabel:GetStringWidth() + 8) or 0) + 8 + eyeW

    for i = 1, #items do items[i]:Hide() end
    -- (the old "count and levels" chips are no longer used)
    if kind ~= 3 or (total == 0 and far == 0 and not HS.ListPending()) then
        for i = 1, #rows do rows[i]:Hide() end
        HideClickRows()
    end
    if kind == 3 then barW = math.max(barW, ROW_W + 12) end
    local listH = 0
    if kind > 1 and (total > 0 or far > 0 or HS.ListPending()) then
        local w, h, count
        if kind == 2 then w, h = LayoutLevels(list) else w, h, count = LayoutRoster(list) end
        w = math.max(w, barW)
        barW = w
        local below = (kind == 3) and ns.partyRowsShown * 20 or 0
        local dw = kind == 3 and ROW_W or w
        if dw ~= detailW or h ~= detailH or below ~= detailBelow then
            detailW, detailH, detailBelow = dw, h, below
            detail:SetSize(dw, h)
            detail:ClearAllPoints()
            detail:SetPoint("TOP", bar, "BOTTOM", 0, -3 - below)
        end
        detailBg:Hide()
        detailEdge:Hide()
        detail:SetShown(kind == 2 or (count or 0) > 0)
        listH = below + h
    else
        detail:Hide()
    end
    if kind == 3 and listH == 0 and ns.partyRowsShown > 0 then listH = ns.partyRowsShown * 20 - 2 end
    -- one panel behind the counter and its list
    if db.background ~= "none" then
        local bh = bar:GetHeight() + (listH > 0 and (listH + 8) or 0)
        if barW ~= backW or bh ~= backH then
            backW, backH = barW, bh
            listBack:ClearAllPoints()
            listBack:SetPoint("TOP", bar, "TOP", 0, 0)
            listBack:SetSize(barW, bh)
        end
        listBack:Show()
    else
        listBack:Hide()
    end
    if barW ~= barWidth then barWidth = barW bar:SetWidth(barW) end
    -- no icon: centre the number (and its text) in the counter
    if path then
        labelX = 28
    else
        local content = label:GetStringWidth()
            + (kind > 1 and (subLabel:GetStringWidth() + 6) or 0)
            + (far > 0 and (guildLabel:GetStringWidth() + 4) or 0)
        labelX = math.max(4, (barW - eyeW - content) / 2)
    end
    if not shaken and labelX ~= placedX then
        placedX = labelX
        label:SetPoint("LEFT", bar, "LEFT", labelX, 0)
    end
end

local shakeT = 0
local acc = 0
local idleDrawn, idleParty, idleOn, idleFaction = false
local breathing, flashing, popping = false, false, false
HS:SetScript("OnUpdate", function(_, elapsed)
    local now = GetTime()
    -- new player: the panel edge flashes red for a moment
    -- three bright red flashes over 1.2 seconds
    if db and db.flash and now - ns.flashAt < 1.2 and listBack:IsShown() then
        local k = math.abs(math.sin((now - ns.flashAt) * math.pi / 0.4))
        if listBack.SetBackdropBorderColor then listBack:SetBackdropBorderColor(0.3 + 0.7 * k, 0.15, 0.1, 1) end
        flashGlow:SetAlpha(0.55 * k)
        flashing = true
    elseif flashing then
        flashing = false
        flashGlow:SetAlpha(0)
        if listBack.SetBackdropBorderColor then listBack:SetBackdropBorderColor(0.22, 0.2, 0.22, 1) end
    end
    -- the number pops when the count goes up
    -- (done with the font size, which every client supports)
    local t = now - popAt
    if db and db.pop and t < 0.5 then
        if not labelFont then labelFont = { label:GetFont() } end
        local f = labelFont
        if f[1] then
            -- grow fast to 1.9x, then bounce back down
            local k = t < 0.12 and (t / 0.12) or (1 - (t - 0.12) / 0.38)
            pcall(label.SetFont, label, f[1], math.floor(f[2] * (1 + 0.9 * k) + 0.5), f[3])
        end
        popping = true
    elseif popping then
        popping = false
        if labelFont and labelFont[1] then pcall(label.SetFont, label, labelFont[1], labelFont[2], labelFont[3]) end
    end
    -- rows fade in, and low-health rows pulse (only touching a row when
    -- something about it actually changes)
    local pulse = 0.5 + 0.5 * math.sin(now * 12)
    local on, pulseOn = db and db.fadeIn, db and db.lowPulse
    for i = 1, HS.On() and #animRows or 0 do
        local r = animRows[i]
        if r:IsShown() then
            if not r.protected then
                -- fade in over half a second while sliding in from the
                -- left; recently seen rows stay dimmed
                local a, slide = 1, 0
                if r.fadeOutAt then
                    a = HS.RECENT_ALPHA
                elseif on and r.fadeAt and now - r.fadeAt < 0.5 then
                    local k = (now - r.fadeAt) / 0.5
                    a, slide = k, 25 * (1 - k)
                end
                if a ~= r.alpha then
                    r.alpha = a
                    r:SetAlpha(a)
                end
                if slide ~= (r.slide or 0) then
                    r.slide = slide
                    r.text:SetPoint("LEFT", r.cls, "RIGHT", 5 - slide, 0)
                end
            end
            if r.lowPulse and pulseOn then
                r.pulsing = true
                r.fill:SetAlpha(0.1 + 0.9 * pulse)
                r.bg:SetColorTexture(1, 0.1, 0.05, 0.35 * pulse)
            elseif r.pulsing then
                r.pulsing = false
                r.fill:SetAlpha(1)
                r.bg:SetColorTexture(1, 1, 1, 0.05)
            end
        end
    end
    -- breathing: the panel slowly fades toward the number's colour and back
    if db and db.breathe and threatR and listBack:IsShown() and listBack.SetBackdropColor then
        local b = BACKGROUNDS[db.background or "dark"]
        if b then
            local t = 0.5 + 0.5 * math.sin(GetTime() * 2 * math.pi / 2)
            local k = 0.75 * t
            listBack:SetBackdropColor(b[2] + (threatR - b[2]) * k, b[3] + (threatG - b[3]) * k,
                b[4] + (threatB - b[4]) * k, b[5])
            breathing = true
        end
    elseif breathing then
        breathing = false
        ApplyBackground()
    end
    -- shake the number for 1 second out of every 5 at +10
    shakeT = shakeT + elapsed
    if shakeOn and (now % 5) < 1 then
        if shakeT > 0.03 then
            shakeT = 0
            shaken = true
            label:SetPoint("LEFT", bar, "LEFT", labelX + math.random(-4, 4), math.random(-3, 3))
        end
    elseif shaken then
        -- put the number back once after a shake
        shaken = false
        placedX = labelX
        label:SetPoint("LEFT", bar, "LEFT", labelX, 0)
    end
    acc = acc + elapsed
    if acc < 0.1 then return end
    acc = 0
    -- Off or paused, or nobody near, nothing shared and nothing fading
    -- out: once the bar shows that, there is nothing to redraw until
    -- something changes.
    if db and (not HS.On() or (not next(seen) and not next(remote) and not HS.ListPending()
        and HS.eyeShown == ((db.targetEye and HS.targetedCount) or 0))) then
        local on = HS.On() and (db.hideEmpty and 2 or 1) or 0
        if idleDrawn and idleParty == ns.partyRowsShown and idleOn == on and idleFaction == db.faction then
            return
        end
        idleDrawn, idleParty, idleOn, idleFaction = true, ns.partyRowsShown, on, db.faction
    else
        idleDrawn = false
    end
    Safe("counter bar", UpdateBar)
end)

-- shared with the files loaded after this one
ns.ApplyBackground = ApplyBackground
ns.Gradient = Gradient
ns.HealthPct = HealthPct
ns.MakeRow = MakeRow
ns.NO_DETAILS = NO_DETAILS
ns.RestoreBarPosition = RestoreBarPosition
ns.SaveBarPosition = SaveBarPosition
ns.StyleRow = StyleRow
ns.UpdateBar = UpdateBar
ns.animRows = animRows
ns.bar = bar
ns.levelHex = levelHex
ns.rosterFrame = rosterFrame
ns.targetedGUIDs = targetedGUIDs
ns.targetedNames = targetedNames
