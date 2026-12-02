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
    soundId = 6674,         -- alert sound (a game sound kit id): bell toll
    chat = false,           -- print a chat line for each new player (/hs chat)
    soundCooldown = 0,      -- (no longer used: every new player gets a sound)
    memory = 60,            -- seconds before the same player triggers a sound again
    autoNameplates = true,  -- keep enemy nameplates on: they are how we see players
    locked = false,         -- bar can't be dragged
    scale = 30 / 26,        -- counter size: 30 px
    partyTargets = true,    -- clickable buttons for party members' targets
    plateCount = true,      -- number beside enemy nameplates: how many of us target them
    targetBanner = true,    -- centre-screen warning + sound when an enemy player targets me
    targetSoundId = 8959,   -- sound for that warning: raid warning (0 = none)
    targetEye = true,       -- eye + count on the counter: enemy players targeting me now
    icon = "skull",         -- counter icon: logo, banner, skull, eye, swords
    background = "stone",   -- list background: none, dark, tooltip, stone, marble
    boxType = 3,            -- 1 count only, 3 full list
    shake = true,           -- shake the number at +10 enemies
    breathe = false,        -- background slowly pulses in the threat colour
    flash = true,           -- panel flashes red when a new Horde player shows up
    pop = true,             -- number pops when the count goes up
    fadeIn = true,          -- new rows slide and fade in
    lowPulse = true,        -- rows pulse when that enemy is under 25% health
    share = true,           -- send my sightings to group HordeSense users
    showShared = true,      -- show sightings from group HordeSense users
    hideEmpty = false,      -- hide the counter while no Horde players are near
    hideInstance = true,    -- pause HordeSense (counter, list, alerts) in dungeons and raids
}

local db
-- on, and not paused for being in a dungeon or raid
function HS.On()
    return db and db.enabled and not (db.hideInstance and HS.inDungeon) and true or false
end
-- in a dungeon or raid? (checked on every loading screen)
function HS.CheckInstance()
    local inside, kind = IsInInstance()
    HS.inDungeon = inside and (kind == "party" or kind == "raid") or false
end
local shakeOn = false
local shaken = false     -- the number is currently off its spot from a shake
local labelFont
local flashAt, popAt, lastAlive = -10, -10, 0
local animRows = {}  -- every list row, for the fade-in and low-health pulse
local threatR, threatG, threatB  -- colour of the number while Horde are near
local labelX = 28  -- where the number starts inside the counter
local placedX = labelX  -- where the number was last put
local ThreatColor
local RunTest, OpenSettings, RunDebug
local seen = {}         -- guid -> { name, last, unit (nameplate token or nil), fake }
local lastSound = 0
-- Players seen only through a target (no nameplate) are re-checked 4 times
-- a second; this short grace keeps them from flickering between checks.
local GRACE = 0.5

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
-- A player counts while their nameplate is loaded, or while you or your
-- group are targeting them. They drop off as soon as that stops.
local function IsDead(unit)
    if not unit then return false end
    local ok, d = pcall(UnitIsDeadOrGhost, unit)
    return ok and Usable(d) and d or false
end

local function ByLiveThenRecent(a, b)
    if a.live ~= b.live then return a.live end
    return a.last > b.last
end

-- Forget players not seen for longer than the memory time, so the list
-- (looped over several times a second) doesn't grow all game long.
local function PruneSeen()
    if not db then return end
    local now = GetTime()
    for guid, e in pairs(seen) do
        if not e.unit and not e.fake and now - (e.last or 0) > db.memory
            and now - (e.lastTarget or 0) > GRACE then
            seen[guid] = nil
        end
    end
end

local function NearbyList()
    local now, list = GetTime(), {}
    for guid, e in pairs(seen) do
        local live = false
        if e.unit then
            local g = Safe("nameplate guid", UnitGUID, e.unit)
            -- The GUID can come back hidden (e.g. in combat). Then trust the
            -- nameplate events: this token still belongs to this player until
            -- NAME_PLATE_UNIT_REMOVED. Dropping them here made players I see
            -- myself turn into guild/party sightings.
            if (Usable(g) and g == guid)
                or (not Usable(g) and HS.plateOwner[e.unit] == guid and UnitExists(e.unit)) then
                live = true
                e.last = now
            else
                e.unit = nil
            end
        end
        if live or e.fake or now - (e.lastTarget or 0) <= GRACE then
            list[#list + 1] = { name = e.name or "?", details = e.details, live = live or e.fake, last = e.last or 0,
                guid = guid, unit = live and e.unit or nil, dead = live and IsDead(e.unit) or false, fake = e.fake }
        end
    end
    table.sort(list, ByLiveThenRecent)
    return list
end

----------------------------------------------------------------------
-- Sightings shared by party/raid members running HordeSense
----------------------------------------------------------------------
local remote = {}       -- sender -> { map, x, y, names = {...}, stats = { name -> {level, hp} }, t }
local REMOTE_TTL = 10   -- seconds a shared sighting stays
HS.mineAt = {}         -- name -> last time I saw them myself

local function ByNewest(a, b) return a.t > b.t end
local NO_REMOTE = {}
-- Only sightings on my own map count as near (the number, +N and rows);
-- anyMap also returns the others, for the tooltip. When my map can't be
-- read (some instances), every sighting counts.
local function RemoteList(anyMap)
    if not db or not db.showShared or not next(remote) then return NO_REMOTE end
    local now, list = GetTime(), {}
    local myMap = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    if not Usable(myMap) then myMap = nil end
    for sender, r in pairs(remote) do
        if now - r.t <= REMOTE_TTL then
            local here = not myMap or r.map == myMap
            if here or anyMap then
                list[#list + 1] = { sender = sender, map = r.map, x = r.x, y = r.y, names = r.names, stats = r.stats,
                    t = r.t, src = r.src, here = here }
            end
        else
            remote[sender] = nil
        end
    end
    table.sort(list, ByNewest)
    return list
end

-- "Name (60, 85%)" for a shared sighting, with whatever the sender knew.
-- On HS, not a local: the file is at Lua's 200-local limit.
HS.SHARED_COLOR = { r = 1, g = 0.6, b = 0.2 }
-- one letter per class in shared sightings, to stay under 255 bytes
HS.CLASS_CODE = { WARRIOR = "W", PALADIN = "P", HUNTER = "H", ROGUE = "R", PRIEST = "I",
    SHAMAN = "S", MAGE = "M", WARLOCK = "L", DRUID = "D", DEATHKNIGHT = "K", MONK = "O", DEMONHUNTER = "E", EVOKER = "V" }
HS.CLASS_OF = {}
for tag, c in pairs(HS.CLASS_CODE) do HS.CLASS_OF[c] = tag end

function HS.SharedLabel(r, name)
    local st = r.stats and r.stats[name]
    if not st then return name end
    local parts = {}
    if st.level then parts[#parts + 1] = st.level > 0 and tostring(st.level) or "??" end
    if st.hp then parts[#parts + 1] = st.hp == 0 and "dead" or (st.hp .. "%") end
    if #parts == 0 then return name end
    return ("%s (%s)"):format(name, table.concat(parts, ", "))
end

-- Names I can already see myself: they're in my own count, so they
-- don't go in the group "+N" (or get a marker).
local function MyNames()
    local mine, now = {}, GetTime()
    for _, e in pairs(seen) do
        if e.unit or e.fake or (e.lastTarget and now - e.lastTarget <= 0.5) then
            if e.name then mine[e.name] = true HS.mineAt[e.name] = now end
        end
    end
    -- A player I just lost sight of stays "mine" until a group report
    -- arrives that was sent after that. An older report is the same sighting
    -- I already had (the sender's next message, within 2-4 seconds, drops or
    -- confirms them), so it must not pop up as a new orange "P" row.
    for nm, t in pairs(HS.mineAt) do
        if not mine[nm] then
            if now - t > REMOTE_TTL then
                HS.mineAt[nm] = nil
            else
                local fresh = false
                for _, r in pairs(remote) do
                    if r.t > t + 0.5 then
                        for _, n in ipairs(r.names) do if n == nm then fresh = true break end end
                        if fresh then break end
                    end
                end
                if not fresh then mine[nm] = true end
            end
        end
    end
    return mine
end

local function RemoteNames()
    if not db or not db.showShared or not next(remote) then return 0 end
    local count, seenName = 0, MyNames()
    for _, r in ipairs(RemoteList()) do
        for _, n in ipairs(r.names) do
            local st = r.stats and r.stats[n]
            if not seenName[n] and not (st and st.hp == 0) then seenName[n] = true count = count + 1 end
        end
    end
    return count
end

-- Group sightings that count in the main number: alive (not shared
-- as dead) and not already in my own count. Those with a known level are
-- also added to the list the number's colour is picked from.
function HS.AddShared(list)
    if not db or not db.showShared or not next(remote) then return 0 end
    local alive, mine = 0, MyNames()
    for _, r in ipairs(RemoteList()) do
        for _, nm in ipairs(r.names) do
            local st = r.stats and r.stats[nm]
            if not mine[nm] and not (st and st.hp == 0) then
                mine[nm] = true
                alive = alive + 1
                if st and st.level then list[#list + 1] = { details = { level = st.level } } end
            end
        end
    end
    return alive
end

----------------------------------------------------------------------
-- Counter bar
----------------------------------------------------------------------
local bar = CreateFrame("Button", "HordeSenseBar", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
bar:SetSize(70, 26)
bar:SetPoint("TOP", Minimap, "BOTTOM", 0, -24)
bar:SetFrameStrata("MEDIUM")
bar:SetClampedToScreen(true)
bar:SetMovable(true)
bar:EnableMouse(true)
bar:RegisterForDrag("LeftButton")
bar:RegisterForClicks("RightButtonUp")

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
-- right now. Kept on HS, the file is at Lua's 200-local limit.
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

local function RestoreBarPosition()
    if db.barPoint then
        local p = db.barPoint
        bar:ClearAllPoints()
        bar:SetPoint(p[1], UIParent, p[2], p[3], p[4])
    end
end

bar:SetScript("OnDragStart", function(self)
    if db and not db.locked and not InCombatLockdown() then self:StartMoving() end
end)
local PlacePartyFrame -- defined below
bar:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    if db then SaveBarPosition() end
    if PlacePartyFrame then PlacePartyFrame() end
end)
bar:SetScript("OnClick", function() OpenSettings() end)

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
            GameTooltip:AddDoubleLine(d.full or p.name, table.concat(parts, " "),
                1, 1, 1, c and c.r or 0.8, c and c.g or 0.8, c and c.b or 0.8)
        else
            GameTooltip:AddLine(p.name, 1, 1, 1)
        end
    end
    -- group sightings, leaving out players I can see myself
    local mine, lines = MyNames(), {}
    for _, r in ipairs(RemoteList(true)) do
        local names = {}
        for _, nm in ipairs(r.names) do if not mine[nm] then names[#names + 1] = HS.SharedLabel(r, nm) end end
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
local partyRowsShown = 0
local targetedGUIDs, targetedNames = {}, {} -- enemies shown as target rows

-- One row of the box 3 list (design 5C): a target-count badge, level and
-- name, class on the right, and the row itself is a health bar.
local ROW_W = 180
local clickDebug = false
local function ClickReport(self, button, down)
    if not clickDebug then return end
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
    r.src:SetPoint("RIGHT", r.right, "LEFT", -5, 0)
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
    local fillW = pct and math.floor(ROW_W * pct + 0.5) or -1
    r.lowPulse = (not dead) and pct and pct < 0.25
    if r.sName == name and r.sLevel == level and r.sColor == color and r.sClass == classTag
        and r.sFill == fillW and r.sEnemy == enemy and r.sDead == dead and r.sCount == count then
        return
    end
    r.sName, r.sLevel, r.sColor, r.sClass = name, level, color, classTag
    r.sFill, r.sEnemy, r.sDead, r.sCount = fillW, enemy, dead, count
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
    r.text:SetText(hex .. (name or "?") .. "|r")
    r.text:SetWidth(math.min(r.text:GetStringWidth() + 1, ROW_W - 64))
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
-- Players who just left keep their row for a moment while it fades out.
local shownBefore, leaving, appearAt = {}, {}, {}
local FADE_OUT = 0.5

local function Lv(p) local l = p.details and p.details.level return (Usable(l) and l > 0) and l or 999 end
local function AliveThenHighest(a, b)
    if a.dead ~= b.dead then return not a.dead end
    return Lv(a) > Lv(b)
end
-- scratch tables, emptied and refilled on each update instead of new ones
local rest, present, withPlate, extra, byUnit, used = {}, {}, {}, {}, {}, {}
local shownIdx, prevShown, prevIdx = {}, {}, {}
local NO_DETAILS = {}

local function LayoutRoster(list)
    table.sort(list, AliveThenHighest)
    wipe(rest)
    for _, p in ipairs(list) do
        if not ((p.guid and targetedGUIDs[p.guid]) or targetedNames[p.name]) then rest[#rest + 1] = p end
    end
    local now = GetTime()
    wipe(present)
    for _, p in ipairs(rest) do present[p.name] = true end
    if db.fadeIn then
        for name, op in pairs(shownBefore) do
            if not present[name] and not leaving[name] then leaving[name] = { p = op, i = shownIdx[name], t = now } end
        end
    end
    -- the fade-in belongs to the player, not the row: rows get reused
    -- when the list re-sorts, which must not replay the animation
    for _, p in ipairs(rest) do
        if not shownBefore[p.name] and not leaving[p.name] then appearAt[p.name] = now end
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
        if present[name] or now - l.t > FADE_OUT then
            leaving[name] = nil
        else
            local q = {}
            for k, v in pairs(l.p) do q[k] = v end
            q.unit, q.leavingAt = nil, l.t
            table.insert(rest, math.min(l.i, #rest + 1), q)
        end
    end

    local function Style(r, p)
        local d = p.details or NO_DETAILS
        r.fadeOutAt = p.leavingAt or false
        r.fadeAt = (not p.leavingAt) and appearAt[p.name] or false
        local pct = p.unit and HealthPct(p.unit) or p.hp
        StyleRow(r, 0, d.level, p.name, d.color, d.classTag, pct, true, p.dead)
        HS.LiveHealth(r, p.unit, pct, p.dead)
        HS.RowEye(r, p.guid)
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
            rosterFrame:SetPoint("TOP", UIParent, "BOTTOMLEFT", cx, bottom - 3 - partyRowsShown * 20)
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
    local mine = MyNames()
    for _, sr in ipairs(RemoteList()) do
        for _, nm in ipairs(sr.names) do
            if not mine[nm] then
                mine[nm] = true
                local st = sr.stats and sr.stats[nm] or NO_DETAILS
                extra[#extra + 1] = { name = nm, shared = true, src = sr.src,
                    details = { level = st.level, color = HS.SHARED_COLOR, classTag = st.classTag },
                    hp = st.hp and st.hp / 100, dead = st.hp == 0 }
            end
        end
    end

    -- plain rows go below the clickable ones
    for n, p in ipairs(extra) do
        local r = rows[n]
        if not r then
            r = CreateFrame("Frame", nil, detail)
            r:SetSize(ROW_W, 18)
            MakeRow(r)
            rows[n] = r
        end
        Style(r, p)
        local y = -(clickShown + n - 1) * 20
        if r.y ~= y then
            r.y = y
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", detail, "TOPLEFT", 0, y)
        end
        r:Show()
    end
    for i = #extra + 1, #rows do rows[i]:Hide() end
    return ROW_W, math.max(1, (clickShown + #extra) * 20 - 2), #extra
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
    if db.hideEmpty and n == 0 and far == 0 and partyRowsShown == 0 then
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
    if kind ~= 3 or (total == 0 and far == 0 and not next(leaving)) then
        for i = 1, #rows do rows[i]:Hide() end
        HideClickRows()
    end
    if kind == 3 then barW = math.max(barW, ROW_W + 12) end
    local listH = 0
    if kind > 1 and (total > 0 or far > 0 or next(leaving)) then
        local w, h, count
        if kind == 2 then w, h = LayoutLevels(list) else w, h, count = LayoutRoster(list) end
        w = math.max(w, barW)
        barW = w
        local below = (kind == 3) and partyRowsShown * 20 or 0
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
    if kind == 3 and listH == 0 and partyRowsShown > 0 then listH = partyRowsShown * 20 - 2 end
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
    if db and db.flash and now - flashAt < 1.2 and listBack:IsShown() then
        local k = math.abs(math.sin((now - flashAt) * math.pi / 0.4))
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
                -- left; fade out over FADE_OUT when the player leaves
                local a, slide = 1, 0
                if on and r.fadeOutAt then
                    a = math.max(0, 1 - (now - r.fadeOutAt) / FADE_OUT)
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
    -- Nobody near, nothing shared and nothing fading out: once the bar
    -- shows that, there is nothing to redraw until something changes.
    if db and not next(seen) and not next(remote) and not next(leaving)
        and HS.eyeShown == ((db.targetEye and HS.targetedCount) or 0) then
        local on = HS.On() and (db.hideEmpty and 2 or 1) or 0
        if idleDrawn and idleParty == partyRowsShown and idleOn == on and idleFaction == db.faction then
            return
        end
        idleDrawn, idleParty, idleOn, idleFaction = true, partyRowsShown, on, db.faction
    else
        idleDrawn = false
    end
    Safe("counter bar", UpdateBar)
end)

----------------------------------------------------------------------
-- Size: picked from a dropdown in the settings (out of combat)
----------------------------------------------------------------------
local partyFrame -- created below
local function ApplyScale()
    if InCombatLockdown() then return end
    bar:SetScale(db.scale)
    if partyFrame then partyFrame:SetScale(db.scale) end
    rosterFrame:SetScale(db.scale)
    if PlacePartyFrame then PlacePartyFrame() end
end

-- A frame's position is stored in its own scaled units, so changing the
-- scale alone would slide it across the screen. Keep the top centre of the
-- counter on the same screen spot instead.
local function SetSize(scale)
    if not db or InCombatLockdown() then return end
    local old = bar:GetScale() or 1
    local cx, top = bar:GetCenter(), bar:GetTop()
    db.scale = scale
    if cx and top then
        bar:ClearAllPoints()
        bar:SetPoint("TOP", UIParent, "BOTTOMLEFT", cx * old / scale, top * old / scale)
    end
    ApplyScale()
    if cx and top then SaveBarPosition() end
end

----------------------------------------------------------------------
-- Party members' targets: one click-to-target button per party member.
-- Targeting needs Blizzard's secure buttons. Their setup can only change
-- out of combat, but they work in combat, and a state driver shows each
-- one only while that party member has a hostile target (rows for
-- anything but Horde players and their pets are kept invisible).
----------------------------------------------------------------------
partyFrame = CreateFrame("Frame", "HordeSensePartyTargets", UIParent)
partyFrame:SetSize(180, 5 * 20)
partyFrame:SetPoint("TOP", UIParent, "CENTER", 0, -200)

-- The buttons are protected, so they are positioned against the screen
-- (under the counter) instead of being attached to it, and only moved
-- out of combat.
PlacePartyFrame = function()
    if InCombatLockdown() then return end
    local cx, bottom = bar:GetCenter(), bar:GetBottom()
    if not cx or not bottom then return end
    partyFrame:ClearAllPoints()
    partyFrame:SetPoint("TOP", UIParent, "BOTTOMLEFT", cx, bottom - 3)
end

local partyButtons = {}
-- Row 1 is your own target, rows 2-5 are party members' targets.
for i = 1, 5 do
    local unit = i == 1 and "target" or ("party" .. (i - 1) .. "target")
    local b = CreateFrame("Button", "HordeSensePartyTarget" .. i, partyFrame, "SecureActionButtonTemplate")
    b:SetSize(180, 18)
    b:SetPoint("TOP", partyFrame, "TOP", 0, -(i - 1) * 20)
    b:RegisterForClicks("AnyUp", "AnyDown")
    -- no "type": WoW Forever blocks addon targeting of enemy players, so
    -- the row is information only (the unit is kept for the click report)
    b:SetAttribute("unit", unit)
    MakeRow(b)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.15)
    b:SetScript("OnEnter", function(self)
        if not self.who or self.filtered then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Targeted by: " .. table.concat(self.who, ", "), 1, 0.82, 0)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b.unit, b.member = unit, i == 1 and "player" or ("party" .. (i - 1))
    b.index, b.slot = i, i
    b:Hide()
    partyButtons[i] = b
end

-- Target rows only show a tooltip, so clicks always go through them to
-- the world (an invisible row could otherwise eat clicks in combat, when
-- its mouse can't be switched off). Hover is switched out of combat only.
function HS.RowMouse(b, on)
    if b.SetMouseMotionEnabled then
        if b:IsMouseMotionEnabled() ~= on then b:SetMouseMotionEnabled(on) end
        if b:IsMouseClickEnabled() then b:SetMouseClickEnabled(false) end
    elseif b:IsMouseEnabled() ~= on then
        b:EnableMouse(on)
    end
end
if not InCombatLockdown() then
    for _, b in ipairs(partyButtons) do HS.RowMouse(b, true) end
end

local function ApplyPartyDrivers()
    if InCombatLockdown() or not RegisterStateDriver then return end
    for i, b in ipairs(partyButtons) do
        if HS.On() and db.partyTargets and db.boxType ~= 1 then
            RegisterStateDriver(b, "visibility", ("[@%s,exists,harm,nodead] show; hide"):format(b.unit))
        else
            UnregisterStateDriver(b, "visibility")
            b:Hide()
        end
    end
end

-- Label and colour can change any time (they are not protected). Order
-- can only change out of combat: the enemy most of the group is targeting
-- goes on top. In combat the order stays as it was.
-- Same enemy? By GUID first (UnitIsUnit can come back hidden, which made
-- one enemy targeted by three of us show as three rows of "1"), then by
-- UnitIsUnit, then by name.
local function SameUnit(a, b)
    if a == b then return true end
    local okA, ga = pcall(UnitGUID, a)
    local okB, gb = pcall(UnitGUID, b)
    if okA and okB and Usable(ga) and Usable(gb) then return ga == gb end
    local ok, same = pcall(UnitIsUnit, a, b)
    if ok and Usable(same) then return same end
    local okN, na = pcall(UnitName, a)
    local okM, nb = pcall(UnitName, b)
    return okN and okM and Usable(na) and Usable(nb) and na == nb or false
end

-- scratch tables reused on every update
local first, shown, order = {}, {}, {}
local function MostTargetedFirst(a, b)
    local fa, fb = first[a] or a, first[b] or b
    if fa ~= fb then
        if fa.count ~= fb.count then return fa.count > fb.count end
        return fa.index < fb.index
    end
    return a.index < b.index
end
local partyIdle = false

-- Only Horde players and their pets belong in the list. The state driver
-- shows a row for any hostile target (mobs too) and can't tell players
-- apart, so other rows are made invisible here and moved to the end.
-- When the game hides a value, the row is not shown.
function HS.IsHordeOrPet(unit)   -- on HS: the file is at Lua's 200-local limit
    local faction = UnitFactionGroup(unit)
    if not Usable(faction) or faction ~= db.faction then return false end
    local pc = UnitPlayerControlled(unit)
    return not Usable(pc) or pc
end

-- Hide a non-Horde row the moment it appears or its target changes,
-- instead of waiting for the next update (which showed mobs briefly).
function HS.FilterRow(b)
    if not b:IsShown() then return end
    b.filtered = not HS.IsHordeOrPet(b.unit)
    if b.filtered then b:SetAlpha(0) end
end
function HS.FilterRows()
    for _, b in ipairs(partyButtons) do HS.FilterRow(b) end
end
-- Checked every frame from a plain frame of our own. (Hooking the secure
-- buttons' OnShow ran our code inside the game's secure show and caused
-- errors in combat.)
HS.filterFrame = CreateFrame("Frame")
HS.filterFrame:SetScript("OnUpdate", function()
    if HS.On() and db.partyTargets then Safe("target rows", HS.FilterRows) end
end)

local function UpdatePartyButtons()
    wipe(first)
    wipe(shown)
    local fight = InCombatLockdown()
    -- turned off (in combat the state drivers can't be removed yet): keep
    -- the rows invisible until they are
    if not HS.On() or not db.partyTargets or db.boxType == 1 then
        for _, b in ipairs(partyButtons) do if b:IsShown() then b:SetAlpha(0) end end
        wipe(targetedGUIDs)
        wipe(targetedNames)
        partyRowsShown = 0
        return
    end
    for _, b in ipairs(partyButtons) do
        if b:IsShown() then
            b.filtered = not HS.IsHordeOrPet(b.unit)
            if not b.filtered then
                shown[#shown + 1] = b
                if not fight then HS.RowMouse(b, true) end
            else
                b:SetAlpha(0)
                if not fight then HS.RowMouse(b, false) end
            end
        end
    end
    -- nobody in the group has a hostile target: clear once, then rest
    if #shown == 0 then
        if partyIdle then return end
        partyIdle = not InCombatLockdown()   -- slots can only be reset out of combat
    else
        partyIdle = false
    end
    for _, b in ipairs(shown) do
        b.count = 0
        b.who = b.who or {}
        wipe(b.who)
        for _, o in ipairs(shown) do
            if SameUnit(b.unit, o.unit) then
                b.count = b.count + 1
                local m = o.member == "player" and "you" or UnitName(o.member)
                b.who[#b.who + 1] = Usable(m) and m or "party"
                first[b] = first[b] or o
            end
        end
    end
    wipe(targetedGUIDs)
    wipe(targetedNames)
    for _, b in ipairs(shown) do
        local name, level = UnitName(b.unit), UnitLevel(b.unit)
        local isPlayer, faction = UnitIsPlayer(b.unit), UnitFactionGroup(b.unit)
        local enemy = Usable(isPlayer) and isPlayer and Usable(faction) and faction == db.faction
        local class, classTag = UnitClass(b.unit)
        local c = enemy and Usable(classTag) and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classTag]
        local pct = HealthPct(b.unit)
        StyleRow(b, b.count, level, Usable(name) and name or "?", c,
            (Usable(isPlayer) and isPlayer and Usable(classTag)) and classTag or nil, pct, enemy)
        HS.LiveHealth(b, b.unit, pct, false)
        -- the same enemy targeted twice shows once, with a count of 2
        b:SetAlpha(first[b] == b and 1 or 0)
        local g = UnitGUID(b.unit)
        if Usable(g) then targetedGUIDs[g] = true end
        HS.RowEye(b, Usable(g) and g or nil)
        if Usable(name) then targetedNames[name] = true end
    end

    if not InCombatLockdown() then
        -- Most-targeted first, duplicates right after their first row,
        -- then hidden buttons, so every button keeps its own slot.
        wipe(order)
        for _, b in ipairs(shown) do order[#order + 1] = b end
        table.sort(order, MostTargetedFirst)
        for _, b in ipairs(partyButtons) do
            if not b:IsShown() or b.filtered then order[#order + 1] = b end
        end
        -- A duplicate sits on top of its first row (it targets the same
        -- enemy, and is invisible), so there are no gaps.
        local slot = 0
        for _, b in ipairs(order) do
            local f = first[b]
            local s2
            if b:IsShown() and f and f ~= b then
                s2 = f.slot
            else
                slot = slot + 1
                s2 = slot
            end
            if b.slot ~= s2 then
                b.slot = s2
                b:ClearAllPoints()
                b:SetPoint("TOP", partyFrame, "TOP", 0, -(s2 - 1) * 20)
            end
        end
    end

    local deepest = 0
    for _, b in ipairs(shown) do
        if (b.slot or b.index) > deepest then deepest = b.slot or b.index end
    end
    partyRowsShown = deepest
end
C_Timer.NewTicker(0.2, function() if db then Safe("party targets", UpdatePartyButtons) end end)

----------------------------------------------------------------------
-- Targeted-by number beside each enemy player's nameplate: how many of
-- you and your group have that player targeted. The badge is anchored to
-- the nameplate (the game moves it), we never read where it is.
----------------------------------------------------------------------
local plateBadges = {}   -- nameplate frame -> badge

local plateDbg = {}

-- The nameplate's health bar, so the badge can match its height.
local function PlateHealthBar(plate)
    local ok, bar = pcall(function()
        local uf = plate.UnitFrame
        return uf and (uf.healthBar or uf.HealthBar or (uf.HealthBarsContainer and uf.HealthBarsContainer.healthBar))
    end)
    return ok and bar or nil
end

local BADGE_BACKDROP = {
    bgFile = "Interface\\Buttons\\WHITE8x8",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 8,
    insets = { left = 2, right = 2, top = 2, bottom = 2 },
}

local function PlaceBadge(b, plate)
    local hb = PlateHealthBar(plate)
    b:ClearAllPoints()
    if hb then
        -- left of the health bar, as tall as it (plus a little)
        b:SetPoint("TOPRIGHT", hb, "TOPLEFT", -3, 3)
        b:SetPoint("BOTTOMRIGHT", hb, "BOTTOMLEFT", -3, -3)
        b:SetWidth(16)
    else
        b:SetSize(16, 16)
        b:SetPoint("RIGHT", plate, "LEFT", 2, 0)
    end
end

-- Square it up to its height and size the number to fit.
local function FitBadge(b)
    local ok, h = pcall(b.GetHeight, b)
    if not ok or not Usable(h) or h <= 0 then h = 16 end
    h = math.max(12, math.floor(h + 0.5))
    if b.size ~= h then
        b.size = h
        b:SetWidth(h)
        b.text:SetFont(STANDARD_TEXT_FONT, math.max(8, math.floor(h * 0.68)), "OUTLINE")
    end
end

local function PlateBadge(plate)
    local b = plateBadges[plate]
    if b then return b end
    local template = BackdropTemplateMixin and "BackdropTemplate" or nil
    -- Parent to the nameplate so it moves, scales and hides with it; if the
    -- game refuses, sit on UIParent and only anchor to the nameplate.
    local ok, err = pcall(function()
        b = CreateFrame("Frame", nil, plate, template)
        PlaceBadge(b, plate)
    end)
    if not ok then
        plateDbg.parentErr = tostring(err)
        b = nil
        ok, err = pcall(function()
            b = CreateFrame("Frame", nil, UIParent, template)
            PlaceBadge(b, plate)
        end)
        if not ok then plateDbg.anchorErr = tostring(err) return nil end
        b.loose = true
    end
    b:SetFrameStrata("HIGH")
    if b.SetBackdrop then
        b:SetBackdrop(BADGE_BACKDROP)
        b:SetBackdropColor(0.88, 0.21, 0.17, 1)
        b:SetBackdropBorderColor(0.45, 0.06, 0.04, 1)
    else
        b.bg = b:CreateTexture(nil, "ARTWORK")
        b.bg:SetAllPoints()
        b.bg:SetColorTexture(0.88, 0.21, 0.17, 1)
    end
    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    b.text:SetPoint("CENTER", b, "CENTER", 1, 0)
    b:Hide()
    plateBadges[plate] = b
    return b
end

local function GroupMembers()
    local m = { "player" }
    if IsInRaid and IsInRaid() then
        for i = 1, 40 do
            local u = "raid" .. i
            if UnitExists(u) and not UnitIsUnit(u, "player") then m[#m + 1] = u end
        end
    elseif IsInGroup and IsInGroup() then
        for i = 1, 4 do
            if UnitExists("party" .. i) then m[#m + 1] = "party" .. i end
        end
    end
    return m
end

local function UpdatePlateCounts()
    for _, b in pairs(plateBadges) do b.used = false end
    plateDbg.enemies, plateDbg.targeted, plateDbg.noPlate, plateDbg.shown = 0, 0, 0, 0
    if HS.On() and db.plateCount and C_NamePlate and C_NamePlate.GetNamePlateForUnit then
        -- what each of us is targeting, by GUID (UnitIsUnit can be hidden)
        local targets = {}
        for _, m in ipairs(GroupMembers()) do
            local tu = (m == "player") and "target" or (m .. "target")
            local g = UnitGUID(tu)
            if Usable(g) then targets[#targets + 1] = { unit = tu, guid = g } end
        end
        -- enemy players are the ones the scanner tracks by nameplate
        for guid, e in pairs(seen) do
            local unit = e.unit
            local ug = unit and UnitGUID(unit)
            if unit and not e.fake and UnitExists(unit) and (not Usable(ug) or ug == guid) then
                plateDbg.enemies = plateDbg.enemies + 1
                local n = 0
                for _, t in ipairs(targets) do
                    if t.guid == guid or SameUnit(t.unit, unit) then n = n + 1 end
                end
                if n > 0 then
                    plateDbg.targeted = plateDbg.targeted + 1
                    local ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, unit)
                    if not ok or not plate then
                        plateDbg.noPlate = plateDbg.noPlate + 1
                    else
                        local b = PlateBadge(plate)
                        if b then
                            FitBadge(b)
                            b.text:SetText(n)
                            b.used = true
                            b:Show()
                            plateDbg.shown = plateDbg.shown + 1
                        end
                    end
                end
            end
        end
    end
    for _, b in pairs(plateBadges) do
        if not b.used then b:Hide() end
    end
end
C_Timer.NewTicker(0.2, function() if db then Safe("nameplate counts", UpdatePlateCounts) end end)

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
HS.plateOwner = {}   -- nameplate token -> guid, so a removed plate is found at once
local plateOwner = HS.plateOwner
local pendingSounds, SOUND_GAP = 0, 0.45
-- Queued sounds play one after another, SOUND_GAP apart. The timer only
-- runs while something is queued.
local soundTimer = false
local function PlayQueued()
    soundTimer = false
    if pendingSounds <= 0 then return end
    local wait = SOUND_GAP - (GetTime() - lastSound)
    if wait <= 0 then
        pendingSounds = pendingSounds - 1
        lastSound = GetTime()
        local id = db and db.soundId or 8959
        if id ~= 0 then PlaySound(id, "Master") end
        wait = SOUND_GAP
    end
    if pendingSounds > 0 then
        soundTimer = true
        C_Timer.After(wait, PlayQueued)
    end
end
local function QueueSounds(n)
    pendingSounds = math.min(pendingSounds + n, 10)
    if not soundTimer then PlayQueued() end
end

local function Alert(guid, name, unit)
    if not HS.On() or not guid then return end
    local now = GetTime()
    local e = seen[guid]
    local isNew = not e or (now - e.last) > db.memory
    if not e then
        e = {}
        seen[guid] = e
    end
    -- keep a real name: a later read can come back hidden ("?"), and then
    -- the same player shared by the group (with the real name) no longer
    -- matches mine and shows twice, once as a party sighting
    if (name and name ~= "?") or not e.name then e.name = name or "?" end
    e.last = now
    if unit then e.unit = unit plateOwner[unit] = guid else e.lastTarget = now end

    if isNew then
        flashAt = now
        -- one sound per new player; a group gives one sound each, played
        -- in a row so they don't overlap into one
        if db.sound then QueueSounds(1) end
        if db.chat then
            Print(("%s player nearby: |cffff5555%s|r"):format(db.faction, e.name or "?"))
        end
    end
end

local function CheckUnit(unit, isPlate)
    local isPlayer = UnitIsPlayer(unit)
    if not Usable(isPlayer) or not isPlayer then return end
    local faction, guid, name = UnitFactionGroup(unit), UnitGUID(unit), UnitName(unit)
    if not Usable(faction) or not Usable(guid) then return end
    if faction ~= db.faction then return end
    Alert(guid, Usable(name) and name or "?", isPlate and unit or nil)
    -- details for the tooltip: full name with surname/title, level, race,
    -- class and guild (whatever the game hands out)
    -- read again while level or class is still unknown (the game can hide
    -- them, e.g. in combat), keeping whatever was read before
    local e = seen[guid]
    if e and not (e.details and e.details.level and e.details.classTag) then
        local old = e.details or NO_DETAILS
        local function Get(f, ...)
            if not f then return end
            local ok, a, b, c = pcall(f, ...)
            if ok and Usable(a) then return a, b, c end
        end
        local full = Get(UnitPVPName, unit)
        local level = Get(UnitLevel, unit)
        local race = Get(UnitRace, unit)
        local class = Get(UnitClass, unit)
        local guild = Get(GetGuildInfo, unit)
        local _, classTag = Get(UnitClass, unit)
        full, level, race = full or old.full, level or old.level, race or old.race
        class, guild, classTag = class or old.class, guild or old.guild, classTag or old.classTag
        if full or level or race or class or guild then
            e.details = {
                full = full, level = level, race = race, class = class, guild = guild,
                color = classTag and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classTag],
                classTag = classTag,
            }
        end
    end
end

-- Rescan every nameplate a few times a second, so a player is never missed
-- because an event fired before we were ready (or not at all).
-- unit tokens built once instead of on every scan
local PLATE_UNITS, RAID_TARGETS, PARTY_TARGETS = {}, {}, {}
for i = 1, 40 do
    PLATE_UNITS[i] = "nameplate" .. i
    RAID_TARGETS[i] = "raid" .. i .. "target"
end
for i = 1, 4 do PARTY_TARGETS[i] = "party" .. i .. "target" end

local scans = 0
local function ScanPlates()
    if not HS.On() then return end
    scans = scans + 1
    if scans % 20 == 0 then PruneSeen() end   -- every 5 seconds
    for i = 1, 40 do
        local unit = PLATE_UNITS[i]
        if UnitExists(unit) then
            -- a plate we already know (same player, details read) needs
            -- nothing more: the counter keeps it fresh through its GUID
            local g = UnitGUID(unit)
            local e = Usable(g) and seen[g]
            if not (e and e.unit == unit and e.details and e.details.level and e.details.classTag) then
                Safe("nameplate scan", CheckUnit, unit, true)
            end
        end
    end
    -- Whoever your group members are targeting, however far away they are.
    if IsInRaid and IsInRaid() then
        for i = 1, 40 do
            local unit = RAID_TARGETS[i]
            if UnitExists(unit) then Safe("raid target", CheckUnit, unit) end
        end
    elseif IsInGroup and IsInGroup() then
        for i = 1, 4 do
            local unit = PARTY_TARGETS[i]
            if UnitExists(unit) then Safe("party target", CheckUnit, unit) end
        end
    end
    -- my own target too: it was read only when it changed, so a target
    -- without a nameplate dropped out after half a second (and then showed
    -- up as a party sighting when someone in the group could see it)
    if UnitExists("target") then Safe("target", CheckUnit, "target") end
    if UnitExists("focus") then Safe("focus", CheckUnit, "focus") end
    if UnitExists("targettarget") then Safe("target's target", CheckUnit, "targettarget") end
end
C_Timer.NewTicker(0.25, ScanPlates)

----------------------------------------------------------------------
-- Targeted by: enemy players whose target is me. Only units the client
-- lets us inspect count (enemy nameplates, target, focus, mouseover), so
-- a stealthed player or one without a nameplate won't show.
-- Kept in a do-block: the file is at Lua's 200-local limit.
----------------------------------------------------------------------
do
    local TARGET_OF = {}   -- unit -> its target's token, built once
    for i = 1, 40 do TARGET_OF[PLATE_UNITS[i]] = PLATE_UNITS[i] .. "target" end
    TARGET_OF.target, TARGET_OF.focus, TARGET_OF.mouseover = "targettarget", "focustarget", "mouseovertarget"
    local EXTRA = { "target", "focus", "mouseover" }
    local KEEP = 1         -- seconds a targeter stays counted after we last saw it
    local REPEAT = 30      -- seconds before the same player can raise the banner again
    local targeters = {}   -- guid -> last time seen targeting me
    local bannerAt = {}    -- guid -> time of its last banner
    local fresh = {}       -- reused: players who just started targeting me
    local myGUID
    function HS.IsTargetingMe(guid) return targeters[guid] ~= nil end

    local function TargetsMe(unit)
        local tu = TARGET_OF[unit]
        if not tu then return false end
        local g = UnitGUID(tu)
        if Usable(g) then return g == myGUID end
        if g == nil then return false end
        -- a hidden GUID: ask the game instead (it may hide that too)
        local ok, same = pcall(UnitIsUnit, tu, "player")
        return ok and Usable(same) and same == true
    end

    local function Check(unit, now)
        if not UnitExists(unit) then return end
        local g = UnitGUID(unit)
        if not Usable(g) then return end
        local e = seen[g]
        if not e or e.fake then return end   -- only enemy players we track
        if TargetsMe(unit) then
            if not targeters[g] then fresh[#fresh + 1] = g end
            targeters[g] = now
        end
    end

    -- the banner: a red band in the upper middle of the screen
    local banner = CreateFrame("Frame", "HordeSenseTargetBanner", UIParent)
    banner:SetSize(560, 40)
    banner:SetPoint("TOP", UIParent, "TOP", 0, -200)
    banner:SetFrameStrata("HIGH")
    banner:EnableMouse(false)
    banner:Hide()
    local left = banner:CreateTexture(nil, "BACKGROUND")
    left:SetPoint("TOPLEFT")
    left:SetPoint("BOTTOMRIGHT", banner, "BOTTOM")
    Gradient(left, 0.6, 0.02, 0.02, 0, 0.6, 0.02, 0.02, 0.8)
    local right = banner:CreateTexture(nil, "BACKGROUND")
    right:SetPoint("TOPLEFT", banner, "TOP")
    right:SetPoint("BOTTOMRIGHT")
    Gradient(right, 0.6, 0.02, 0.02, 0.8, 0.6, 0.02, 0.02, 0)
    local text = banner:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    text:SetPoint("CENTER")
    text:SetTextColor(1, 0.85, 0.8)
    pcall(text.SetShadowOffset, text, 2, -2)
    local HOLD, FADE = 2.5, 0.8
    local shownAt = 0
    banner:SetScript("OnUpdate", function(self)
        local t = GetTime() - shownAt
        if t >= HOLD + FADE then self:Hide() return end
        self:SetAlpha(t < 0.15 and (t / 0.15) or (t > HOLD and (1 - (t - HOLD) / FADE)) or 1)
    end)

    function HS.ShowTargetBanner(e, more)
        local d = e.details or NO_DETAILS
        local name = e.name or "?"
        local c = d.color
        if c then name = ("|cff%02x%02x%02x%s|r"):format(c.r * 255, c.g * 255, c.b * 255, name) end
        local info = {}
        if d.class then info[#info + 1] = d.class end
        info[#info + 1] = (d.level and d.level > 0) and d.level or "??"
        local msg = ("TARGETED BY %s (%s)"):format(name, table.concat(info, " "))
        if more and more > 0 then msg = msg .. ("  +%d more"):format(more) end
        text:SetText(msg)
        shownAt = GetTime()
        banner:SetAlpha(0)
        banner:Show()
        local id = db and db.targetSoundId or 8959
        if id ~= 0 then PlaySound(id, "Master") end
    end

    function HS.UpdateTargeted()
        if not HS.On() or not (db.targetBanner or db.targetEye) then
            if HS.targetedCount ~= 0 then wipe(targeters) HS.targetedCount = 0 end
            return
        end
        myGUID = myGUID or UnitGUID("player")
        if not Usable(myGUID) then myGUID = nil return end
        local now = GetTime()
        wipe(fresh)
        for unit in pairs(plateOwner) do Check(unit, now) end
        for i = 1, 3 do Check(EXTRA[i], now) end
        local n = 0
        for g, t in pairs(targeters) do
            if now - t > KEEP or not seen[g] then targeters[g] = nil else n = n + 1 end
        end
        HS.targetedCount = n
        if not db.targetBanner or #fresh == 0 then return end
        -- one banner per player per REPEAT seconds; several at once share one
        local show, more = nil, 0
        for g, t in pairs(bannerAt) do
            if now - t > REPEAT then bannerAt[g] = nil end
        end
        for _, g in ipairs(fresh) do
            if not bannerAt[g] then
                bannerAt[g] = now
                if show then more = more + 1 else show = g end
            end
        end
        if show then HS.ShowTargetBanner(seen[show], more) end
    end
    C_Timer.NewTicker(0.25, function() Safe("targeted by", HS.UpdateTargeted) end)

    -- /hs test targeted: a fake player targets you for about 5 seconds
    function HS.RunTargetedTest()
        local g = "HordeSense-Test-T" .. math.random(1e6)
        seen[g] = { name = "Test Orc", last = GetTime(), fake = true, details = {
            full = "Test Orc", level = 60, race = "Orc", class = "Rogue", classTag = "ROGUE",
            color = RAID_CLASS_COLORS and RAID_CLASS_COLORS.ROGUE } }
        targeters[g] = GetTime() + 4   -- counted until KEEP after this
        HS.targetedCount = HS.targetedCount + 1
        HS.ShowTargetBanner(seen[g], 0)
        C_Timer.After(8, function() seen[g] = nil end)
    end
end

HS:SetScript("OnEvent", function(_, event, arg1, ...)
    if event == "ADDON_LOADED" then
        if arg1 ~= ADDON then return end
        HordeSenseDB = HordeSenseDB or {}
        for k, v in pairs(DEFAULTS) do
            if HordeSenseDB[k] == nil then HordeSenseDB[k] = v end
        end
        db = HordeSenseDB
        if not db.simpleUI then   -- one-time switch to the simpler defaults
            db.chat = false
            db.simpleUI = true
        end
        RestoreBarPosition()
        ApplyScale()
        ApplyBackground()
        ApplyPartyDrivers()
    elseif event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_REGEN_ENABLED" then
        HS.CheckInstance()
        EnsureNameplates()
        ApplyScale()
        ApplyPartyDrivers()
        if event == "PLAYER_ENTERING_WORLD" then
            C_Timer.After(1, function()
                if InCombatLockdown() then return end
                if db.barPoint then SaveBarPosition() end
                PlacePartyFrame()
            end)
        end
    elseif event == "NAME_PLATE_UNIT_ADDED" then
        Safe("nameplate", CheckUnit, arg1, true)
    elseif event == "NAME_PLATE_UNIT_REMOVED" then
        local g = plateOwner[arg1]
        plateOwner[arg1] = nil
        local e = g and seen[g]
        if e and e.unit == arg1 then e.unit = nil end
    elseif event == "PLAYER_TARGET_CHANGED" then
        Safe("target rows", HS.FilterRows)
        Safe("target", CheckUnit, "target")
    elseif event == "UNIT_TARGET" then
        Safe("target rows", HS.FilterRows)
    elseif event == "UPDATE_MOUSEOVER_UNIT" then
        Safe("mouseover", CheckUnit, "mouseover")
    elseif event == "CHAT_MSG_ADDON" then
        Safe("shared sighting", HS.OnAddonMessage, arg1, ...)
    elseif event == "PLAYER_LEVEL_UP" then
        -- level colours are relative to your level: rebuild them
        wipe(levelHex)
        for _, r in ipairs(animRows) do r.sName = nil end
    end
end)

HS:RegisterEvent("ADDON_LOADED")
HS:RegisterEvent("PLAYER_ENTERING_WORLD")
HS:RegisterEvent("PLAYER_REGEN_ENABLED")
HS:RegisterEvent("NAME_PLATE_UNIT_ADDED")
HS:RegisterEvent("NAME_PLATE_UNIT_REMOVED")
HS:RegisterEvent("PLAYER_TARGET_CHANGED")
HS:RegisterEvent("UNIT_TARGET")
HS:RegisterEvent("UPDATE_MOUSEOVER_UNIT")
HS:RegisterEvent("CHAT_MSG_ADDON")
HS:RegisterEvent("PLAYER_LEVEL_UP")

----------------------------------------------------------------------
-- Group spotting
-- Addons may read *your own* map position. So every HordeSense user sends
-- "I see these Horde players, and I'm standing here" to their party/raid,
-- and everyone else in the group shows a marker at that spot.
----------------------------------------------------------------------
local PREFIX = "HordeSense"
if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
    C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
end

local function MyPosition()
    if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition) then return end
    local map = C_Map.GetBestMapForUnit("player")
    if not Usable(map) then return end
    local pos = C_Map.GetPlayerMapPosition(map, "player")
    if not pos then return end
    local x, y = pos:GetXY()
    if not Usable(x) or not Usable(y) then return end
    return map, x, y
end

-- Sightings go to my party/raid only (not the guild): one copy per
-- update, which lets updates go out every second within the game's
-- addon message limit.
local function Send(msg)
    local send = C_ChatInfo and C_ChatInfo.SendAddonMessage
    if not send or not IsInGroup then return end
    -- a battleground group is an "instance" group: it takes INSTANCE_CHAT,
    -- not PARTY/RAID (clients without the categories have one group)
    local HOME, INST = LE_PARTY_CATEGORY_HOME, LE_PARTY_CATEGORY_INSTANCE
    local home
    if HOME then home = IsInGroup(HOME) else home = IsInGroup() end
    if home then
        local raid = IsInRaid and (HOME and IsInRaid(HOME) or (not HOME and IsInRaid()))
        pcall(send, PREFIX, msg, raid and "RAID" or "PARTY")
    end
    if INST and IsInGroup(INST) then pcall(send, PREFIX, msg, "INSTANCE_CHAT") end
end

local lastSentNames, lastSentAt = "", 0
-- Message: 1;faction;map;x;y;names;stats
-- names is "A,B,C"; stats (added later, older clients ignore it) is
-- "level:health%:class" per name in the same order, e.g. "60:85:W,58::",
-- class as one letter (HS.CLASS_CODE), an empty
-- part when unknown, level -1 for "??" and health 0 for dead.
local function Broadcast()
    if not db or not db.enabled or not db.share then return end
    local players = {}
    for _, p in ipairs(NearbyList()) do
        -- never share the test players (Test alert) with the group
        if p.live and not p.fake then players[#players + 1] = p end
    end
    local now = GetTime()
    if #players == 0 then
        -- tell others once that the area is clear
        if lastSentNames ~= "" then Send("1;" .. db.faction .. ";clear") lastSentNames = "" end
        return
    end
    -- sorted, so the same players always give the same text and the
    -- "has it changed" check below doesn't fire on a reshuffle
    table.sort(players, function(a, b) return a.name < b.name end)
    local map, x, y = MyPosition()
    if not map then return end
    local head = ("1;%s;%d;%.4f;%.4f;"):format(db.faction, map, x, y)
    local names, stats, size = {}, {}, #head + 1
    for _, p in ipairs(players) do
        local lv = p.details and p.details.level
        local hp = p.dead and 0 or HealthPct(p.unit)
        local ct = p.details and p.details.classTag
        local st = ((Usable(lv) and lv) and tostring(lv) or "") .. ":" ..
            (hp and tostring(math.floor(hp * 100 + 0.5)) or "") .. ":" ..
            (ct and HS.CLASS_CODE[ct] or "")
        -- addon messages are capped at 255 bytes
        if size + #p.name + #st + 2 > 255 then break end
        size = size + #p.name + #st + 2
        names[#names + 1] = p.name
        stats[#stats + 1] = st
    end
    local body = table.concat(names, ",") .. ";" .. table.concat(stats, ",")
    -- send when anything changes (at most every second), and every 3
    -- seconds while it holds
    if now - lastSentAt < 0.9 then return end
    if body == lastSentNames and now - lastSentAt < 3 then return end
    Send(head .. body)
    lastSentNames, lastSentAt = body, now
end
C_Timer.NewTicker(1, function() Safe("share", Broadcast) end)

-- "hi" every 30 seconds (and on login / group changes), so everyone can
-- see who in the group runs HordeSense. Older clients skip it.
HS.users = {}       -- sender -> last heard from
HS.USER_TTL = 75    -- seconds
function HS.SayHi()
    if not db or not db.enabled or not db.share then return end
    HS.lastHi = GetTime()
    Send("1;" .. db.faction .. ";hi")
end
function HS.UserList()
    local list, now = {}, GetTime()
    for name, t in pairs(HS.users) do
        if now - t <= HS.USER_TTL then list[#list + 1] = name else HS.users[name] = nil end
    end
    table.sort(list)
    return list
end
C_Timer.NewTicker(30, function() Safe("hi", HS.SayHi) end)
HS.hiWatch = CreateFrame("Frame")
HS.hiWatch:RegisterEvent("PLAYER_ENTERING_WORLD")
HS.hiWatch:RegisterEvent("GROUP_ROSTER_UPDATE")
HS.hiWatch:SetScript("OnEvent", function()
    -- several roster events come at once: one hi, a few seconds later
    if HS.hiPending then return end
    HS.hiPending = true
    C_Timer.After(3, function() HS.hiPending = false Safe("hi", HS.SayHi) end)
end)

local myName
function HS.OnAddonMessage(prefix, msg, channel, sender)
    if prefix ~= PREFIX or not db or not db.showShared then return end
    -- only from my group: guild copies (older versions) and whispers are
    -- ignored
    if channel ~= "PARTY" and channel ~= "RAID" and channel ~= "INSTANCE_CHAT" then return end
    if not myName then
        local n = UnitName("player")
        myName = Usable(n) and n or nil
    end
    local short = sender and sender:match("^[^-]+") or sender
    if not short or short == myName then return end
    -- the same message again (a heartbeat):
    -- just keep the sighting fresh
    local now = GetTime()
    local old = remote[short]
    if old and old.msg == msg then old.t = now HS.users[short] = now return end
    local ver, faction, map, x, y, names, stats = strsplit(";", msg)
    if ver ~= "1" or faction ~= db.faction then return end
    -- anyone who sends us anything runs HordeSense and shares with us
    local known = HS.users[short] and now - HS.users[short] <= HS.USER_TTL
    HS.users[short] = now
    if map == "hi" then
        -- a newcomer: say hi back (once in a while) so they see us too
        if not known and now - (HS.lastHi or 0) > 10 then C_Timer.After(1 + math.random() * 3, HS.SayHi) end
        return
    end
    if map == "clear" then remote[short] = nil return end
    map, x, y = tonumber(map), tonumber(x), tonumber(y)
    if not (map and x and y and names) then return end
    local list = { strsplit(",", names) }
    -- level and health per name, from newer senders
    local info
    if stats and stats ~= "" then
        info = {}
        local parts = { strsplit(",", stats) }
        for i, nm in ipairs(list) do
            local lv, hp, cl = (parts[i] or ""):match("^(-?%d*):(%d*):?(%a*)$")
            lv, hp, cl = tonumber(lv), tonumber(hp), HS.CLASS_OF[cl or ""]
            if lv or hp or cl then info[nm] = { level = lv, hp = hp, classTag = cl } end
        end
    end
    -- "P": every shared sighting now comes from my party/raid
    remote[short] = { map = map, x = x, y = y, names = list, stats = info, t = GetTime(), msg = msg,
        src = "P" }
end

-- Markers on the minimap for shared sightings (placed the way Herbsense
-- places its herb pins: by map position, minimap zoom and rotation).
local RADIUS_OUT = { [0] = 233.33, 200, 166.67, 133.33, 100, 66.67 }
local RADIUS_IN  = { [0] = 150, 120, 90, 60, 40, 25 }
local CIRCLE = "Interface\\CHARACTERFRAME\\TempPortraitAlphaMask"
local mapYards = {}
local function MapYards(map)
    if mapYards[map] == nil then
        local ok, w, h = pcall(C_Map.GetMapWorldSize, map)
        mapYards[map] = (ok and Usable(w) and Usable(h) and w > 0 and h > 0) and { w, h } or false
    end
    return mapYards[map] or nil
end

local markerLayer = CreateFrame("Frame", nil, Minimap)
markerLayer:SetAllPoints()
markerLayer:SetFrameLevel((Minimap:GetFrameLevel() or 1) + 5)
local markers = {}
local function Marker(i)
    local m = markers[i]
    if not m then
        m = CreateFrame("Frame", nil, markerLayer)
        m:SetSize(14, 14)
        local function Round(tex, inset, r, g, b)
            tex:SetPoint("TOPLEFT", inset, -inset)
            tex:SetPoint("BOTTOMRIGHT", -inset, inset)
            tex:SetColorTexture(r, g, b, 1)
            local mask = m:CreateMaskTexture()
            mask:SetTexture(CIRCLE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
            mask:SetAllPoints(tex)
            tex:AddMaskTexture(mask)
        end
        Round(m:CreateTexture(nil, "ARTWORK", nil, 1), 0, 0, 0, 0)
        Round(m:CreateTexture(nil, "ARTWORK", nil, 2), 2, 1, 0.45, 0.05)
        m:EnableMouse(true)
        m:SetScript("OnEnter", function(self)
            if not self.info then return end
            GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
            local labels = {}
            for i, nm in ipairs(self.info.names) do labels[i] = HS.SharedLabel(self.info, nm) end
            GameTooltip:AddLine(table.concat(labels, ", "), 1, 0.4, 0.2)
            GameTooltip:AddLine(("Seen by %s, %ds ago, within about 40 yards of here"):format(
                self.info.sender, GetTime() - self.info.t), 0.8, 0.8, 0.8, true)
            GameTooltip:Show()
        end)
        m:SetScript("OnLeave", function() GameTooltip:Hide() end)
        markers[i] = m
    end
    return m
end

local markersShown = 0
local function UpdateMarkers()
    local shown = 0
    -- nothing shared: no position or map lookups, just hide what's there
    if HS.On() and db.showShared and next(remote) and Minimap:IsVisible() then
        local map, px, py = MyPosition()
        local yd = map and MapYards(map)
        if yd then
            local zoom = Minimap:GetZoom() or 0
            local radius = ((IsIndoors and IsIndoors()) and RADIUS_IN or RADIUS_OUT)[zoom] or 233.33
            local half = (Minimap:GetWidth() or 140) / 2
            local rotate = GetCVar("rotateMinimap") == "1"
            local f = 0
            if rotate and GetPlayerFacing then
                local v = GetPlayerFacing()
                f = Usable(v) and v or 0
            end
            local cf, sf = math.cos(f), math.sin(f)
            local mine = MyNames()
            for _, r in ipairs(RemoteList()) do
                local unseen = false
                for _, n in ipairs(r.names) do if not mine[n] then unseen = true end end
                if r.map == map and unseen then
                    local east = (r.x - px) * yd[1]
                    local north = -(r.y - py) * yd[2]
                    local x, y = east, north
                    if rotate then x, y = east * cf + north * sf, -east * sf + north * cf end
                    local d = math.sqrt(x * x + y * y)
                    local edge = d > radius * 0.92
                    if edge then x, y = x / d * radius * 0.92, y / d * radius * 0.92 end
                    shown = shown + 1
                    local m = Marker(shown)
                    m.info = r
                    m:ClearAllPoints()
                    m:SetPoint("CENTER", Minimap, "CENTER", x / radius * half, y / radius * half)
                    m:SetAlpha(edge and 0.6 or 1)
                    m:Show()
                end
            end
        end
    end
    for i = shown + 1, markersShown do markers[i]:Hide() end
    markersShown = shown
end

local markerAcc = 0
markerLayer:SetScript("OnUpdate", function(_, elapsed)
    markerAcc = markerAcc + elapsed
    if markerAcc < 0.1 then return end
    markerAcc = 0
    Safe("shared markers", UpdateMarkers)
end)

----------------------------------------------------------------------
-- Test and debug
----------------------------------------------------------------------
RunTest = function()
    local guid = "HordeSense-Test-" .. math.random(1e6)
    lastSound = 0
    Alert(guid, "Test Orc")
    if db.sound then QueueSounds(4) end -- one sound per fake player
    -- Five fake players, so every box type has something to show.
    local fakes = {
        { "Test Orc", 32, "Orc", "Rogue", "ROGUE" },
        { "Test Troll", 30, "Troll", "Warrior", "WARRIOR" },
        { "Test Undead", 20, "Undead", "Mage", "MAGE" },
        { "Test Undead Two", 20, "Undead", "Mage", "MAGE" },
        { "Test Tauren", 15, "Tauren", "Priest", "PRIEST" },
    }
    seen[guid] = nil
    for i, f in ipairs(fakes) do
        local g = guid .. "-" .. i
        seen[g] = { name = f[1], last = GetTime(), fake = true, details = {
            full = f[1] .. " Bloodfang", level = f[2], race = f[3], class = f[4],
            guild = "Test Guild", color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[f[5]], classTag = f[5] } }
        C_Timer.After(8, function() seen[g] = nil end)
    end
end

-- A fake sighting from a group member: an orange "+3", their rows
-- and a minimap marker a little north of you, for about 10 seconds.
-- It goes through the same code as a real message.
function HS.RunSharedTest()
    if not db.showShared then Print("turn on sharing sightings with my group first") end
    local map, x, y = MyPosition()
    if not map then map, x, y = 0, 0.5, 0.5 end
    local yd = MapYards(map)
    if yd then y = math.max(0, y - 25 / yd[2]) end   -- about 25 yards north
    remote["Test Party Member"] = nil
    HS.OnAddonMessage(PREFIX, ("1;%s;%d;%.4f;%.4f;Test Shaman,Test Hunter,Test Warlock;60:45:S,-1:80:H,58:0:L")
        :format(db.faction, map, x, y), "PARTY", "Test Party Member")
    HS.users["Test Party Member"] = nil   -- not a real HordeSense user
end

RunDebug = function()
    Safe("debug", function()
        local plates = 0
        for i = 1, 40 do if UnitExists("nameplate" .. i) then plates = plates + 1 end end
        Print(("nameplates=%d nearby=%d nameplateShowEnemies=%s nameplateRange=%s bar=%s"):format(
            plates, #NearbyList(), tostring(GetCVar("nameplateShowEnemies")),
            tostring(GetCVar("nameplateMaxDistance")), tostring(bar:IsShown())))
        Print(("plate numbers: option=%s enemies=%s targeted=%s noPlate=%s shown=%s parentErr=%s anchorErr=%s"):format(
            tostring(db.plateCount), tostring(plateDbg.enemies), tostring(plateDbg.targeted),
            tostring(plateDbg.noPlate), tostring(plateDbg.shown),
            tostring(plateDbg.parentErr), tostring(plateDbg.anchorErr)))
    end)
end

----------------------------------------------------------------------
-- Settings panel (Options > AddOns > HordeSense)
----------------------------------------------------------------------
-- The page the game shows (Options > AddOns > HordeSense). Everything sits
-- on a scrolling child, so the page works at any window size.
local page = CreateFrame("Frame")
page.name = "HordeSense"
page:Hide()

local scroll = CreateFrame("ScrollFrame", "HordeSenseOptionsScroll", page, "UIPanelScrollFrameTemplate")
scroll:SetPoint("TOPLEFT", 0, -4)
scroll:SetPoint("BOTTOMRIGHT", -28, 4)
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
subtitle:SetText("Counts Horde players near you and plays a sound when a new one shows up. Hover the counter for details, drag it to move it, right-click it to open this page.")

-- Layout cursor: each Header/AddCheck/Dropdown goes below the last one.
local Y = -14
local function Header(text)
    if Y < -14 then Y = Y - 14 end
    local h = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    h:SetPoint("TOPLEFT", subtitle, "BOTTOMLEFT", 0, Y)
    h:SetText(text)
    local line = panel:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(1, 0.82, 0, 0.25)
    line:SetHeight(1)
    line:SetPoint("LEFT", h, "RIGHT", 8, 0)
    line:SetWidth(420)
    Y = Y - 16
end

local checks = {}
local function AddCheck(key, label, onChange)
    local cb = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
    cb:SetPoint("TOPLEFT", subtitle, "BOTTOMLEFT", -2, Y)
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
local refreshers = {}
local function Dropdown(text, choices, get, set)
    local y = Y - 6
    Y = Y - 32
    local lbl = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    lbl:SetPoint("TOPLEFT", subtitle, "BOTTOMLEFT", 2, y)
    lbl:SetText(text)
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
        dd:SetPoint("TOPLEFT", subtitle, "BOTTOMLEFT", 120, y + 4)
        dd:SetWidth(170)
        ShowText = function()
            if dd.GenerateMenu then pcall(dd.GenerateMenu, dd) end
            local name = NameOf(get())
            if dd.OverrideText then pcall(dd.OverrideText, dd, name)
            elseif dd.SetText then pcall(dd.SetText, dd, name) end
        end
        refreshers[#refreshers + 1] = ShowText
        return
    end
    if okDD and dd then dd:Hide() end
    local b = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    b:SetSize(170, 22)
    b:SetPoint("TOPLEFT", subtitle, "BOTTOMLEFT", 120, y + 4)
    b:SetScript("OnClick", function(self)
        local i = 1
        for n, c in ipairs(choices) do if c[1] == get() then i = n end end
        i = i % #choices + 1
        set(choices[i][1])
        self:SetText(choices[i][2])
    end)
    refreshers[#refreshers + 1] = function() b:SetText(NameOf(get())) end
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

-- General
Header("General")
AddCheck("enabled", "Enable HordeSense", function(v) db.enabled = v ApplyPartyDrivers() end)
AddCheck("locked", "Lock the counter in place", function(v) db.locked = v end)
AddCheck("hideEmpty", "Hide the counter while no Horde players are nearby (hide when 0)",
    function(v) db.hideEmpty = v UpdateBar() end)
AddCheck("hideInstance", "Hide HordeSense in dungeons and raids (no counter, list or alerts)",
    function(v) db.hideInstance = v ApplyPartyDrivers() UpdateBar() end)
-- every setting back to the defaults (the counter keeps its place)
Button("Reset to default settings", 200, subtitle, 0, Y - 4, function()
    if InCombatLockdown() then Print("can't reset settings in combat") return end
    for k, v in pairs(DEFAULTS) do db[k] = v end
    ApplyScale()
    ApplyBackground()
    ApplyPartyDrivers()
    UpdateBar()
    local onShow = page:GetScript("OnShow")
    if onShow then onShow(page) end
    Print("settings reset to defaults")
end)
Y = Y - 34

-- Alerts
Header("Alert")
AddCheck("sound", "Play a sound when a new Horde player shows up", function(v) db.sound = v end)
Dropdown("Spotted sound", SOUNDS,
    function() return db and (db.soundId or 8959) end,
    function(v) if db then db.soundId = v; if v ~= 0 then PlaySound(v, "Master") end end end)
AddCheck("targetBanner", "Warn me in the middle of the screen (with a sound) when a Horde player targets me",
    function(v) db.targetBanner = v end)
Dropdown("Targeted sound", SOUNDS,
    function() return db and (db.targetSoundId or 8959) end,
    function(v) if db then db.targetSoundId = v; if v ~= 0 then PlaySound(v, "Master") end end end)
AddCheck("targetEye", "Show an eye on the counter and on the rows of Horde players targeting me", function(v)
    db.targetEye = v
    UpdateBar()
end)

-- Group and targets
Header("Group and targets")
AddCheck("partyTargets", "Show who my group is targeting (Full list box)", function(v)
    db.partyTargets = v
    ApplyPartyDrivers()
end)
AddCheck("plateCount", "Show how many of us target an enemy beside its nameplate", function(v)
    db.plateCount = v
end)
AddCheck("share", "Share sightings with my group", function(v)
    db.share = v
    db.showShared = v
end)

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
Button("Reset position", 160, subtitle, 0, Y - 4, function()
    if InCombatLockdown() then return end
    db.barPoint = nil
    db.scale = DEFAULTS.scale
    bar:ClearAllPoints()
    bar:SetPoint("TOP", Minimap, "BOTTOM", 0, -24)
    ApplyScale()
end)
Y = Y - 34

-- Animations
Header("Animations")
AddCheck("flash", "Flash the panel red when a new Horde player shows up", function(v) db.flash = v end)
AddCheck("pop", "Pop the number when the count goes up", function(v) db.pop = v end)
AddCheck("fadeIn", "Slide rows in, fade them out when a player leaves", function(v) db.fadeIn = v end)
AddCheck("lowPulse", "Pulse a row when that enemy is under 25% health", function(v) db.lowPulse = v end)
AddCheck("shake", "Shake the number when an enemy is 10+ levels above you", function(v) db.shake = v end)
AddCheck("breathe", "Breathing background in the number's colour", function(v) db.breathe = v end)

-- Test: last group on the page
Header("Test")
Button("Test alert", 160, subtitle, 0, Y - 4, function() RunTest() end)
Button("Test party sighting", 160, subtitle, 170, Y - 4, function() HS.RunSharedTest() end)
Button("Test targeted", 160, subtitle, 340, Y - 4, function() HS.RunTargetedTest() end)
Y = Y - 34
-- tall enough for everything, so the scroll bar reaches the buttons
panel:SetHeight(-Y + 120)

page:SetScript("OnShow", function()
    if not db then return end
    checks.enabled:SetChecked(db.enabled)
    checks.sound:SetChecked(db.sound)
    checks.share:SetChecked(db.share)
    checks.locked:SetChecked(db.locked)
    checks.hideEmpty:SetChecked(db.hideEmpty)
    checks.hideInstance:SetChecked(db.hideInstance)
    checks.partyTargets:SetChecked(db.partyTargets)
    checks.plateCount:SetChecked(db.plateCount)
    checks.targetBanner:SetChecked(db.targetBanner)
    checks.targetEye:SetChecked(db.targetEye)
    checks.shake:SetChecked(db.shake)
    checks.breathe:SetChecked(db.breathe)
    checks.flash:SetChecked(db.flash)
    checks.pop:SetChecked(db.pop)
    checks.fadeIn:SetChecked(db.fadeIn)
    checks.lowPulse:SetChecked(db.lowPulse)
    for _, f in ipairs(refreshers) do f() end
end)

-- Fill in the dropdowns' current choice once saved settings are loaded.
local refreshAtLogin = CreateFrame("Frame")
refreshAtLogin:RegisterEvent("PLAYER_LOGIN")
refreshAtLogin:SetScript("OnEvent", function()
    for _, f in ipairs(refreshers) do pcall(f) end
end)

local settingsCategory
if Settings and Settings.RegisterCanvasLayoutCategory then
    settingsCategory = Settings.RegisterCanvasLayoutCategory(page, "HordeSense")
    Settings.RegisterAddOnCategory(settingsCategory)
elseif InterfaceOptions_AddCategory then
    InterfaceOptions_AddCategory(page)
end

OpenSettings = function()
    if settingsCategory and Settings.OpenToCategory then
        Settings.OpenToCategory(settingsCategory:GetID())
    elseif InterfaceOptionsFrame_OpenToCategory then
        InterfaceOptionsFrame_OpenToCategory(page)
        InterfaceOptionsFrame_OpenToCategory(page)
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
        ApplyPartyDrivers()   -- out of combat now, or when combat ends
        Print(db.enabled and "enabled" or "disabled")
    elseif cmd == "chat" then
        db.chat = not db.chat
        Print("chat lines " .. (db.chat and "on" or "off"))
    elseif cmd == "sound" then
        db.sound = not db.sound
        Print("sound " .. (db.sound and "on" or "off"))
    elseif cmd == "faction" and (arg == "horde" or arg == "alliance") then
        db.faction = arg == "horde" and "Horde" or "Alliance"
        wipe(seen)
        Print("now counting " .. db.faction .. " players")
    elseif cmd == "test" and arg == "party" then
        HS.RunSharedTest()
    elseif cmd == "test" and arg == "targeted" then
        HS.RunTargetedTest()
    elseif cmd == "test" then
        RunTest()
    elseif cmd == "debug" then
        RunDebug()
    elseif cmd == "clicks" then
        clickDebug = not clickDebug
        Print("click report " .. (clickDebug and "on: click a row and look at chat" or "off"))
    elseif cmd == "config" or cmd == "options" then
        OpenSettings()
    else
        Print("/hs on | off | sound | chat | test | test party | test targeted | config | debug | faction horde or alliance")
        Print(("status: %s, sound %s, counting %s"):format(
            db.enabled and "on" or "off", db.sound and "on" or "off", db.faction))
    end
end
