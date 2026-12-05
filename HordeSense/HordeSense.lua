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
    recentTime = 30,        -- seconds a player who left stays at the bottom ("Recently seen"), dimmed (0 = off)
    lowPulse = true,        -- rows pulse when that enemy is under 25% health
    share = true,           -- send my sightings to group HordeSense users
    showShared = true,      -- show sightings from group HordeSense users
    hideEmpty = false,      -- hide the counter while no Horde players are near
    hideInstance = true,    -- pause HordeSense (counter, list, alerts) in dungeons and raids
    kosAlert = true,        -- KOS banner + sound when a blacklisted player is near
    kosSoundId = 8459,      -- sound for that banner: PvP queue pop (0 = none)
    partyAlert = true,      -- sound when my party spots a new Horde player (off: party sightings are silent, KOS too)
    partyAlertSoundId = 6674,    -- sound for that: bell toll (0 = none)
    gyTrack = true,         -- count kills and deaths for the graveyard (Graveyard.lua)
    gyShare = true,         -- party members and friends can visit my graveyard
    gyScale = 1.2,          -- graveyard window size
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

-- for Graveyard.lua, which loads after this file
function HS.DB() return db end
HS.seen, HS.Usable, HS.Print, HS.Safe = seen, Usable, Print, Safe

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

-- A sound when my party spots a Horde player I don't see myself: once per
-- player per memory time, one sound per batch. Off, party sightings make
-- no sound at all (the KOS banner for one still shows, silently).
HS.partyHeard = {}
function HS.PartySoundTick()
    if not db or not db.showShared or not HS.On() or not next(remote) then return end
    local now, fresh, mine = GetTime(), 0, MyNames()
    for _, r in ipairs(RemoteList()) do
        for _, nm in ipairs(r.names) do
            local st = r.stats and r.stats[nm]
            if not mine[nm] and not (st and st.hp == 0) then
                local last = HS.partyHeard[nm]
                if not last or now - last > db.memory then fresh = fresh + 1 end
                HS.partyHeard[nm] = now
            end
        end
    end
    for nm, t in pairs(HS.partyHeard) do
        if now - t > db.memory then HS.partyHeard[nm] = nil end
    end
    local id = db.partyAlertSoundId or 6674
    if fresh > 0 and db.partyAlert and id ~= 0 then PlaySound(id, "Master") end
end
C_Timer.NewTicker(0.5, function() Safe("party sound", HS.PartySoundTick) end)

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

-- Default spot: the top of the screen, left of the minimap (the author's
-- own layout), in the counter's units at the default 30 px size. The
-- counter is clamped to the screen, so smaller screens keep it in view.
HS.DEFAULT_BAR_POINT = { "TOP", "BOTTOMLEFT", 1430.93, 921.40 }
local function RestoreBarPosition()
    local p = db.barPoint or HS.DEFAULT_BAR_POINT
    bar:ClearAllPoints()
    bar:SetPoint(p[1], UIParent, p[2], p[3], p[4])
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
-- right-click: settings; shift + left-click: the graveyard
bar:SetScript("OnClick", function(_, button)
    if button == "LeftButton" then
        if IsShiftKeyDown() and HS.OpenGraveyard then HS.OpenGraveyard() end
        return
    end
    OpenSettings()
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
            GameTooltip:AddDoubleLine((HS.IsKos(p.name) and HS.KOS_ICON or "") .. (d.full or p.name), table.concat(parts, " "),
                1, 1, 1, c and c.r or 0.8, c and c.g or 0.8, c and c.b or 0.8)
        else
            GameTooltip:AddLine((HS.IsKos(p.name) and HS.KOS_ICON or "") .. p.name, 1, 1, 1)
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
    GameTooltip:AddLine("Shift + left-click: graveyard", 0.5, 0.8, 1)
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

local function LayoutRoster(list)
    table.sort(list, AliveThenHighest)
    wipe(rest)
    for _, p in ipairs(list) do
        if not ((p.guid and targetedGUIDs[p.guid]) or targetedNames[p.name]) then rest[#rest + 1] = p end
    end
    local now = GetTime()
    wipe(present)
    -- players the group targets sit in the target rows up top: still near
    for _, p in ipairs(list) do present[p.name] = true end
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
    -- group sightings that stopped being reported move to recently seen
    -- too (keeping their orange name and "P" tag)
    local sharedNow, sharedBefore = HS.sharedPrev or {}, HS.sharedBefore or {}
    wipe(sharedNow)
    for _, p in ipairs(extra) do if p.shared then sharedNow[p.name] = p end end
    if recentFor > 0 then
        for name, op in pairs(sharedBefore) do
            if not sharedNow[name] and not present[name] and not leaving[name] then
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
    for _, p in ipairs(extra) do used[p.name] = true end
    for name, l in pairs(leaving) do
        if used[name] then leaving[name] = nil else recent[#recent + 1] = l end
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
    -- Nobody near, nothing shared and nothing fading out: once the bar
    -- shows that, there is nothing to redraw until something changes.
    if db and not next(seen) and not next(remote) and not HS.ListPending()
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
        e.hist = nil   -- a new encounter: a new line in the history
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
    if e and not e.fake and HS.On() then HS.HistNote(e) end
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
        -- not in DEFAULTS, so "Reset to default settings" never empties it
        if type(db.blacklist) ~= "table" then db.blacklist = {} end
        if type(db.history) ~= "table" then db.history = {} end
        db.gyChat, db.gyQuiet, db.gyButton = nil, nil, nil   -- removed graveyard options
        if not db.recent30 then   -- one-time: the old 60 s default becomes the new 30 s
            if db.recentTime == 60 then db.recentTime = 30 end
            db.recent30 = true
        end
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
    if prefix ~= PREFIX or not db then return end
    -- graveyard visits come as whispers too (Graveyard.lua)
    if msg:find("^1;[^;]*;gy") then
        if HS.GY and channel ~= "GUILD" then HS.GY.OnMessage(msg, channel, sender) end
        return
    end
    -- only from my group: guild copies (older versions) and whispers are
    -- ignored
    if channel ~= "PARTY" and channel ~= "RAID" and channel ~= "INSTANCE_CHAT" then return end
    if not myName then
        local n = UnitName("player")
        myName = Usable(n) and n or nil
    end
    local short = sender and sender:match("^[^-]+") or sender
    if not short or short == myName then return end
    -- a group member offering their blacklist ("Send my list")
    if msg:find("^1;[^;]*;bl;") then HS.OnBlacklistChunk(short, msg) return end
    if not db.showShared then return end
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
-- Blacklist (kill on sight)
-- Players on the list get a red skull on their row, and a KOS banner with
-- its own sound when they come near you or a group member running
-- HordeSense spots them. The list lives in HordeSenseDB.blacklist, which
-- is saved per account, so every character shares it:
--   name -> { note, added, last (time()), count, zone, from }
-- Wrapped in a function: the main chunk is at Lua's 200-local limit.
----------------------------------------------------------------------
HS.KOS_ICON = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_8:13:13:0:0:64:64:0:64:0:64:255:40:40|t"
function HS.IsKos(name)
    local bl = db and db.blacklist
    return (name and bl and bl[name]) and true or false
end

function HS.InitBlacklist()
    local NOTE_MAX = 100   -- bytes; keeps one entry inside one addon message

    -- "gorzak" -> "Gorzak" (the way the game writes names); realm dropped
    function HS.BLNorm(name)
        if type(name) ~= "string" then return nil end
        name = name:match("^%s*(.-)%s*$"):match("^[^-%s]*")
        if not name or name == "" or name == "?" then return nil end
        local first, rest = name:match("^([%z\1-\127\194-\244][\128-\191]*)(.*)$")
        if not first then return nil end
        return first:upper() .. rest:lower()
    end

    -- notes go in addon messages and chat: no escape codes or separators
    local function CleanNote(note)
        note = tostring(note or ""):gsub("[|%^~%c]", " "):gsub("%s+", " "):match("^%s*(.-)%s*$")
        if #note > NOTE_MAX then
            note = note:sub(1, NOTE_MAX):gsub("[\192-\255][\128-\191]*$", "")
        end
        return note
    end

    -- Settings page refresh (defined with the page further down)
    local function Changed()
        if HS.BLRefresh then HS.BLRefresh() end
        if HS.HistRefresh then HS.HistRefresh() end
    end

    function HS.BLAdd(name, note, quiet)
        name = HS.BLNorm(name)
        if not name or not db then return end
        local e = db.blacklist[name]
        if e then
            e.note = CleanNote(note)
            if not quiet then Print(("note for %s saved"):format(name)) end
        else
            db.blacklist[name] = { note = CleanNote(note), added = time(), last = 0, count = 0 }
            if not quiet then Print(("|cffff4040%s|r added to your blacklist"):format(name)) end
        end
        Changed()
    end

    function HS.BLRemove(name)
        name = HS.BLNorm(name)
        if not name or not db then return end
        if not db.blacklist[name] then Print(name .. " is not on your blacklist") return end
        db.blacklist[name] = nil
        Print(name .. " removed from your blacklist")
        Changed()
    end

    function HS.BLClear()
        wipe(db.blacklist)
        Print("blacklist cleared")
        Changed()
    end

    function HS.BLCount()
        local n = 0
        for _ in pairs(db.blacklist) do n = n + 1 end
        return n
    end

    ------------------------------------------------------------------
    -- Popups: note box, remove, clear, add by name, group offer
    ------------------------------------------------------------------
    local function EditBoxOf(dialog)
        if dialog.GetEditBox then
            local ok, eb = pcall(dialog.GetEditBox, dialog)
            if ok and eb then return eb end
        end
        return dialog.editBox or dialog.EditBox
    end
    local function DataOf(dialog, data) return data or dialog.data end
    -- Enter in the box = the first button; Escape = close
    local function EnterPressed(eb)
        local dialog = eb:GetParent()
        local info = dialog and dialog.which and StaticPopupDialogs[dialog.which]
        if info and info.OnAccept then info.OnAccept(dialog, dialog.data) end
        if dialog then dialog:Hide() end
    end
    local function EscapePressed(eb) local d = eb:GetParent() if d then d:Hide() end end

    StaticPopupDialogs.HORDESENSE_BL_NOTE = {
        text = "HordeSense blacklist: |cffff4040%s|r\n\nNote (optional), for example where they ganked you:",
        button1 = SAVE or "Save", button2 = CANCEL or "Cancel",
        hasEditBox = true, maxLetters = NOTE_MAX, editBoxWidth = 260,
        OnShow = function(self, data)
            local eb = EditBoxOf(self)
            local e = db.blacklist[DataOf(self, data) or ""]
            if eb then eb:SetText(e and e.note or "") eb:HighlightText() eb:SetFocus() end
        end,
        OnAccept = function(self, data)
            local eb = EditBoxOf(self)
            HS.BLAdd(DataOf(self, data), eb and eb:GetText() or "")
        end,
        EditBoxOnEnterPressed = EnterPressed, EditBoxOnEscapePressed = EscapePressed,
        timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
    }
    StaticPopupDialogs.HORDESENSE_BL_REMOVE = {
        text = "Remove |cffff4040%s|r from your HordeSense blacklist?",
        button1 = YES or "Yes", button2 = NO or "No",
        OnAccept = function(self, data) HS.BLRemove(DataOf(self, data)) end,
        timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
    }
    StaticPopupDialogs.HORDESENSE_BL_CLEAR = {
        text = "Remove all %s players from your HordeSense blacklist? This can't be undone.",
        button1 = YES or "Yes", button2 = NO or "No",
        OnAccept = function() HS.BLClear() end,
        timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
    }
    StaticPopupDialogs.HORDESENSE_BL_NAME = {
        text = "Add a player to your HordeSense blacklist.\n\nName:",
        button1 = ACCEPT or "Next", button2 = CANCEL or "Cancel",
        hasEditBox = true, maxLetters = 24,
        OnShow = function(self)
            local eb = EditBoxOf(self)
            if eb then eb:SetText("") eb:SetFocus() end
        end,
        OnAccept = function(self)
            local eb = EditBoxOf(self)
            local name = HS.BLNorm(eb and eb:GetText())
            -- the next box opens once this one has closed
            if name then C_Timer.After(0, function() HS.BLAskNote(name) end) end
        end,
        EditBoxOnEnterPressed = EnterPressed, EditBoxOnEscapePressed = EscapePressed,
        timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
    }
    StaticPopupDialogs.HORDESENSE_BL_OFFER = {
        text = "|cffffd200%s|r wants to share their HordeSense blacklist with you: %s.\n\nAdd them to your list?",
        button1 = ACCEPT or "Accept", button2 = IGNORE or "Ignore",
        OnAccept = function(self, data) HS.BLMerge(DataOf(self, data)) end,
        timeout = 60, whileDead = true, hideOnEscape = true, preferredIndex = 3,
    }

    function HS.BLAskNote(name)
        name = HS.BLNorm(name)
        if not name then return end
        StaticPopup_Show("HORDESENSE_BL_NOTE", name, nil, name)
    end
    function HS.BLAskRemove(name)
        name = HS.BLNorm(name)
        if name then StaticPopup_Show("HORDESENSE_BL_REMOVE", name, nil, name) end
    end
    function HS.BLAskClear()
        local n = HS.BLCount()
        if n == 0 then Print("your blacklist is empty") return end
        StaticPopup_Show("HORDESENSE_BL_CLEAR", n)
    end
    function HS.BLAskName() StaticPopup_Show("HORDESENSE_BL_NAME") end

    ------------------------------------------------------------------
    -- Right-click on a row of the HordeSense list
    ------------------------------------------------------------------
    local function Menu(owner, name)
        if MenuUtil and MenuUtil.CreateContextMenu then
            local ok = pcall(MenuUtil.CreateContextMenu, owner, function(_, root)
                root:CreateTitle(name)
                if HS.IsKos(name) then
                    root:CreateButton("Edit blacklist note", function() HS.BLAskNote(name) end)
                    root:CreateButton("Remove from blacklist", function() HS.BLAskRemove(name) end)
                else
                    root:CreateButton("Add to blacklist", function() HS.BLAskNote(name) end)
                end
            end)
            if ok then return end
        end
        -- clients without the context menu: go straight to the box
        if HS.IsKos(name) then HS.BLAskRemove(name) else HS.BLAskNote(name) end
    end

    function HS.RowMenu(r)
        r:EnableMouse(true)
        r:SetScript("OnMouseUp", function(self, button)
            local name = self.hsName
            if button == "RightButton" and name and name ~= "?" then Menu(self, name) end
        end)
        r:SetScript("OnEnter", function(self)
            local name = self.hsName
            if not name or name == "?" then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            local e = db.blacklist[name]
            if e then
                GameTooltip:AddLine(HS.KOS_ICON .. " " .. name .. ": on your blacklist", 1, 0.3, 0.3)
                if e.note and e.note ~= "" then GameTooltip:AddLine(e.note, 1, 1, 1, true) end
            else
                GameTooltip:AddLine(name, 1, 1, 1)
            end
            GameTooltip:AddLine("Right-click: blacklist", 0.5, 0.8, 1)
            GameTooltip:Show()
        end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end

    ------------------------------------------------------------------
    -- KOS banner: below the "targeted by" one, with the note under it
    ------------------------------------------------------------------
    local banner = CreateFrame("Frame", "HordeSenseKosBanner", UIParent)
    banner:SetSize(620, 58)
    banner:SetPoint("TOP", UIParent, "TOP", 0, -246)
    banner:SetFrameStrata("HIGH")
    banner:EnableMouse(false)
    banner:Hide()
    local left = banner:CreateTexture(nil, "BACKGROUND")
    left:SetPoint("TOPLEFT")
    left:SetPoint("BOTTOMRIGHT", banner, "BOTTOM")
    Gradient(left, 0.25, 0, 0, 0, 0.35, 0, 0, 0.9)
    local right = banner:CreateTexture(nil, "BACKGROUND")
    right:SetPoint("TOPLEFT", banner, "TOP")
    right:SetPoint("BOTTOMRIGHT")
    Gradient(right, 0.35, 0, 0, 0.9, 0.25, 0, 0, 0)
    local line = banner:CreateTexture(nil, "ARTWORK")
    line:SetHeight(2)
    line:SetPoint("TOPLEFT", 120, 0)
    line:SetPoint("TOPRIGHT", -120, 0)
    line:SetColorTexture(1, 0.15, 0.1, 0.9)
    local main = banner:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    main:SetPoint("TOP", 0, -9)
    main:SetTextColor(1, 0.82, 0.78)
    pcall(main.SetShadowOffset, main, 2, -2)
    local sub = banner:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    sub:SetPoint("TOP", main, "BOTTOM", 0, -6)
    sub:SetWidth(580)
    sub:SetWordWrap(false)
    sub:SetTextColor(0.92, 0.92, 0.92)
    local HOLD, FADE = 4, 1
    local shownAt = 0
    banner:SetScript("OnUpdate", function(self)
        local t = GetTime() - shownAt
        if t >= HOLD + FADE then self:Hide() return end
        self:SetAlpha(t < 0.15 and (t / 0.15) or (t > HOLD and (1 - (t - HOLD) / FADE)) or 1)
    end)

    local function ClassName(classTag, class)
        if class then return class end
        if not classTag then return nil end
        local names = LOCALIZED_CLASS_NAMES_MALE
        return names and names[classTag] or (classTag:sub(1, 1) .. classTag:sub(2):lower())
    end

    -- hit = { name, level, class, classTag, sender }
    function HS.ShowKosBanner(hit, more)
        local name = hit.name
        local c = hit.classTag and RAID_CLASS_COLORS and RAID_CLASS_COLORS[hit.classTag]
        local shown = c and ("|cff%02x%02x%02x%s|r"):format(c.r * 255, c.g * 255, c.b * 255, name) or name
        local info = {}
        local cls = ClassName(hit.classTag, hit.class)
        if cls then info[#info + 1] = cls end
        info[#info + 1] = (Usable(hit.level) and hit.level > 0) and hit.level or "??"
        local msg = ("%s KOS: %s (%s) %s"):format(HS.KOS_ICON, shown, table.concat(info, " "),
            hit.sender and ("spotted by " .. hit.sender) or "is nearby")
        if more and more > 0 then msg = msg .. ("  +%d more"):format(more) end
        local e = db.blacklist[name]
        local note = e and e.note or ""
        main:SetText(msg)
        sub:SetText(note ~= "" and ('"' .. note .. '"') or "")
        banner:SetHeight(note ~= "" and 58 or 38)
        shownAt = GetTime()
        banner:SetAlpha(0)
        banner:Show()
        local id = db.kosSoundId or 8459
        -- spotted by my party: silent unless party sightings have sound on
        if id ~= 0 and (not hit.sender or db.partyAlert) then PlaySound(id, "Master") end
    end

    -- a chat line for each, since the banner shows only the first
    local function KosLine(hit)
        local e = db.blacklist[hit.name]
        local note = e and e.note or ""
        Print(("|cffff4040KOS|r %s %s%s"):format(hit.name, hit.sender and ("spotted by " .. hit.sender) or "is nearby",
            note ~= "" and (": " .. note) or ""))
    end

    ------------------------------------------------------------------
    -- Who on the list is near: my own sightings first, then my group's.
    -- Twice a second, and nothing at all while the list is empty.
    ------------------------------------------------------------------
    local near = {}    -- name -> last time they were near (GetTime)
    local fresh = {}   -- reused: hits that just came near
    local stamp = 0
    local function Present(name, now, level, class, classTag, sender)
        local last = near[name]
        near[name] = now
        if last and now - last <= db.memory then return end
        -- a new encounter: it counts, and it alerts
        local e = db.blacklist[name]
        e.count = (e.count or 0) + 1
        e.last = time()
        local zone = GetZoneText and GetZoneText()
        e.zone = (Usable(zone) and zone ~= "") and zone or nil
        e.by = sender
        fresh[#fresh + 1] = { name = name, level = level, class = class, classTag = classTag, sender = sender }
    end

    function HS.KosTick()
        local bl = db and db.blacklist
        if not bl or not next(bl) or not HS.On() then return end
        local now = GetTime()
        wipe(fresh)
        for _, e in pairs(seen) do
            local name = e.name
            if name and bl[name] and not e.fake and (e.unit or now - (e.lastTarget or 0) <= GRACE) then
                local d = e.details or NO_DETAILS
                Present(name, now, d.level, d.class, d.classTag, nil)
            end
        end
        for _, r in ipairs(RemoteList()) do
            for _, name in ipairs(r.names) do
                if bl[name] and near[name] ~= now then
                    local st = r.stats and r.stats[name] or NO_DETAILS
                    Present(name, now, st.level, nil, st.classTag, r.sender)
                end
            end
        end
        -- forget who left, now and then
        if now - stamp > 10 then
            stamp = now
            for name, t in pairs(near) do
                if now - t > db.memory then near[name] = nil end
            end
        end
        if #fresh == 0 then return end
        Changed()
        if not db.kosAlert then return end
        for i = 1, #fresh do KosLine(fresh[i]) end
        HS.ShowKosBanner(fresh[1], #fresh - 1)
    end
    C_Timer.NewTicker(0.5, function() Safe("blacklist", HS.KosTick) end)

    -- /hs test kos: the banner with a made-up player and note
    function HS.RunKosTest()
        HS.ShowKosBanner({ name = "Test Orc", level = 60, classTag = "ROGUE" }, 0)
        sub:SetText('"camped me at the Crossroads (test)"')
        banner:SetHeight(58)
    end

    ------------------------------------------------------------------
    -- "Send my list": offered to my party/raid in a few addon messages,
    --   1;faction;bl;id;part;parts;Name~note^Name~note
    -- Each member gets a popup and chooses to accept or ignore it.
    ------------------------------------------------------------------
    local sending = false
    function HS.BLSend()
        if not (IsInGroup and IsInGroup()) then Print("join a party or raid to send your blacklist") return end
        if sending then Print("still sending your blacklist, one moment") return end
        local entries = {}
        for name, e in pairs(db.blacklist) do
            -- test players (the page's Test button) never go to the group
            if not e.test then entries[#entries + 1] = name .. "~" .. CleanNote(e.note) end
        end
        if #entries == 0 then Print("your blacklist is empty") return end
        table.sort(entries)
        local id = tostring(math.random(100000, 999999))
        local head = ("1;%s;bl;%s;00;00;"):format(db.faction, id)
        local room = 255 - #head
        local parts, cur = {}, ""
        for _, entry in ipairs(entries) do
            if cur ~= "" and #cur + 1 + #entry > room then parts[#parts + 1] = cur cur = "" end
            cur = (cur == "") and entry or (cur .. "^" .. entry)
        end
        parts[#parts + 1] = cur
        if #parts > 99 then Print("your blacklist is too long to send in one go") return end
        -- one message a second, inside the game's addon message limit
        sending = true
        for i, part in ipairs(parts) do
            C_Timer.After((i - 1) * 1, function()
                Send(("1;%s;bl;%s;%d;%d;%s"):format(db.faction, id, i, #parts, part))
                if i == #parts then sending = false end
            end)
        end
        Print(("offering your blacklist (%d players) to your group; each member chooses to accept it or not")
            :format(#entries))
    end

    local incoming = {}   -- sender -> { id, total, got, parts }
    function HS.OnBlacklistChunk(sender, msg)
        local faction, id, part, total, body = msg:match("^1;([^;]*);bl;(%w+);(%d+);(%d+);(.*)$")
        if not faction or faction ~= db.faction then return end
        part, total = tonumber(part), tonumber(total)
        if not part or not total or total < 1 or total > 99 or part < 1 or part > total then return end
        local t = incoming[sender]
        if not t or t.id ~= id then
            t = { id = id, total = total, got = 0, parts = {} }
            incoming[sender] = t
        end
        if t.parts[part] then return end
        t.parts[part] = body
        t.got = t.got + 1
        if t.got < t.total then return end
        incoming[sender] = nil
        local list, count, new = {}, 0, 0
        for i = 1, t.total do
            for entry in (t.parts[i] or ""):gmatch("[^%^]+") do
                local name, note = entry:match("^([^~]+)~?(.*)$")
                name = HS.BLNorm(name)
                if name and not list[name] and count < 500 then
                    list[name] = note or ""
                    count = count + 1
                    if not db.blacklist[name] then new = new + 1 end
                end
            end
        end
        if count == 0 then return end
        if new == 0 then
            Print(("%s shared their blacklist; you already have all %d players"):format(sender, count))
            return
        end
        local what = ("%d players, %d new to you"):format(count, new)
        StaticPopup_Show("HORDESENSE_BL_OFFER", sender, what, { from = sender, list = list })
    end

    -- Accepted: add the players I don't have yet (my own notes stay)
    function HS.BLMerge(data)
        if not data or not data.list then return end
        local added = 0
        for name, note in pairs(data.list) do
            if not db.blacklist[name] then
                db.blacklist[name] = { note = CleanNote(note), added = time(), last = 0, count = 0, from = data.from }
                added = added + 1
            end
        end
        Print(("added %d players from %s's blacklist"):format(added, data.from or "?"))
        Changed()
    end

    ------------------------------------------------------------------
    -- /hs bl ...
    ------------------------------------------------------------------
    local function TargetName()
        if not UnitExists("target") then return nil end
        local isPlayer = UnitIsPlayer("target")
        if not Usable(isPlayer) or not isPlayer then return nil end
        local me = UnitIsUnit("target", "player")
        if Usable(me) and me then return nil end
        local name = UnitName("target")
        return Usable(name) and name or nil
    end

    function HS.BLSlash(rest)
        local sub, args = (rest or ""):match("^(%S*)%s*(.-)%s*$")
        sub = (sub or ""):lower()
        if sub == "add" then
            local name, note = args:match("^(%S+)%s*(.-)$")
            name = HS.BLNorm(name) or TargetName()
            if not name then Print("target a player, or type /hs bl add Name (note)") return end
            if note and note ~= "" then HS.BLAdd(name, note) else HS.BLAskNote(name) end
        elseif sub == "remove" or sub == "rm" or sub == "del" or sub == "delete" then
            local name = HS.BLNorm(args:match("^(%S+)")) or TargetName()
            if not name then Print("target a player, or type /hs bl remove Name") return end
            HS.BLRemove(name)
        elseif sub == "list" then
            local names = {}
            for name in pairs(db.blacklist) do names[#names + 1] = name end
            table.sort(names)
            Print(#names == 0 and "your blacklist is empty"
                or ("blacklist (%d): %s"):format(#names, table.concat(names, ", ")))
        elseif sub == "send" then
            HS.BLSend()
        elseif sub == "clear" then
            HS.BLAskClear()
        elseif sub == "" or sub == "show" then
            if HS.OpenBlacklist then HS.OpenBlacklist() end
        else
            Print("/hs bl | bl add [Name] [note] | bl remove [Name] | bl list | bl send | bl clear")
        end
    end
end
HS.InitBlacklist()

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
AddCheck("hideInstance", "Hide in dungeons and raids",
    function(v) db.hideInstance = v ApplyPartyDrivers() UpdateBar() end, 290)

-- Alerts
Header("Alerts")
do
    local h = panel:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    h:SetPoint("TOPLEFT", subtitle, "BOTTOMLEFT", 219, Y + 4)
    h:SetText("Sound")
    Y = Y - 8
end
HS.AlertRow("sound", "New Horde player nearby", "soundId", 8959, function() RunTest() end)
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
AddCheck("gyShare", "Let my party and friends visit my graveyard", function(v) db.gyShare = v end, 330)
Button("Open graveyard", 160, subtitle, 0, Y - 2, function() if HS.OpenGraveyard then HS.OpenGraveyard(true) end end)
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
    PlacePartyFrame()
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
-- Options > AddOns > HordeSense > Blacklist: every player on the list,
-- with their note, when they were last seen and how many times.
----------------------------------------------------------------------
function HS.InitBlacklistPage()
    local bp = CreateFrame("Frame")
    bp.name = "Blacklist"
    bp.parent = "HordeSense"
    bp:Hide()

    local head = bp:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    head:SetPoint("TOPLEFT", 16, -16)
    head:SetText("HordeSense: Blacklist")
    local about = bp:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    about:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -8)
    about:SetWidth(580)
    about:SetJustifyH("LEFT")
    about:SetText("")

    local function Btn(text, width, x, onClick)
        local b = CreateFrame("Button", nil, bp, "UIPanelButtonTemplate")
        b:SetSize(width, 24)
        b:SetPoint("TOPLEFT", about, "BOTTOMLEFT", x, -12)
        b:SetText(text)
        b:SetScript("OnClick", onClick)
        return b
    end
    Btn("Add player", 110, 0, function() HS.BLAskName() end)
    Btn("Send my list to group", 170, 116, function() HS.BLSend() end)
    -- destructive: off to the right, away from the others
    Btn("Clear list", 90, 490, function() HS.BLAskClear() end)

    -- columns: name, note, last seen, times seen, then two buttons
    local COLS = { { "Name", 0, 105 }, { "Note", 110, 200 }, { "Last seen", 315, 125 }, { "Times", 445, 35 } }
    for _, c in ipairs(COLS) do
        local fs = bp:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
        fs:SetPoint("TOPLEFT", about, "BOTTOMLEFT", c[2] + 4, -48)
        fs:SetText(c[1])
    end
    local count = bp:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    count:SetPoint("TOPRIGHT", about, "BOTTOMLEFT", 606, -48)
    count:SetJustifyH("RIGHT")

    local sf = CreateFrame("ScrollFrame", "HordeSenseBlacklistScroll", bp, "UIPanelScrollFrameTemplate")
    sf:SetPoint("TOPLEFT", about, "BOTTOMLEFT", 0, -64)
    sf:SetPoint("BOTTOMRIGHT", bp, "BOTTOMRIGHT", -30, 44)
    -- test buttons under the list: the KOS banner, and sample players to
    -- see the page filled in (pressing again removes them)
    local kosT = CreateFrame("Button", nil, bp, "UIPanelButtonTemplate")
    kosT:SetSize(130, 24)
    kosT:SetPoint("BOTTOMLEFT", bp, "BOTTOMLEFT", 16, 12)
    kosT:SetText("Test KOS alert")
    kosT:SetScript("OnClick", function() HS.RunKosTest() end)
    local listT = CreateFrame("Button", nil, bp, "UIPanelButtonTemplate")
    listT:SetSize(130, 24)
    listT:SetPoint("LEFT", kosT, "RIGHT", 6, 0)
    listT:SetText("Test list")
    listT:SetScript("OnClick", function() HS.BLTestToggle() end)
    local child = CreateFrame("Frame", nil, sf)
    child:SetSize(610, 20)
    sf:SetScrollChild(child)
    HS.SmoothScroll(sf, 48)
    local empty = child:CreateFontString(nil, "ARTWORK", "GameFontDisable")
    empty:SetPoint("TOPLEFT", 4, -8)
    empty:SetText("Your blacklist is empty.")

    local function Ago(t)
        if not t or t == 0 then return "never" end
        local d = time() - t
        if d < 60 then return "just now" end
        if d < 3600 then return math.floor(d / 60) .. "m ago" end
        if d < 86400 then return math.floor(d / 3600) .. "h ago" end
        return math.floor(d / 86400) .. "d ago"
    end

    local lines = {}
    local function Line(i)
        local l = lines[i]
        if l then return l end
        l = CreateFrame("Frame", nil, child)
        l:SetSize(610, 22)
        l:SetPoint("TOPLEFT", 0, -(i - 1) * 24)
        l.bg = l:CreateTexture(nil, "BACKGROUND")
        l.bg:SetAllPoints()
        l.bg:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.04 or 0.08)
        l.cells = {}
        for n, c in ipairs(COLS) do
            local fs = l:CreateFontString(nil, "ARTWORK", n == 1 and "GameFontNormal" or "GameFontHighlightSmall")
            fs:SetPoint("LEFT", c[2] + 4, 0)
            fs:SetWidth(c[3])
            fs:SetJustifyH("LEFT")
            fs:SetWordWrap(false)
            l.cells[n] = fs
        end
        l.cells[1]:SetTextColor(1, 0.35, 0.3)
        l.edit = CreateFrame("Button", nil, l, "UIPanelButtonTemplate")
        l.edit:SetSize(52, 20)
        l.edit:SetPoint("LEFT", 485, 0)
        l.edit:SetText("Edit")
        l.edit:SetScript("OnClick", function(self) HS.BLAskNote(self:GetParent().name) end)
        l.del = CreateFrame("Button", nil, l, "UIPanelButtonTemplate")
        l.del:SetSize(66, 20)
        l.del:SetPoint("LEFT", 541, 0)
        l.del:SetText("Remove")
        l.del:SetScript("OnClick", function(self) HS.BLAskRemove(self:GetParent().name) end)
        -- the full note and where it came from, on hover
        l:EnableMouse(true)
        l:SetScript("OnEnter", function(self)
            local e = db.blacklist[self.name or ""]
            if not e then return end
            GameTooltip:SetOwner(self, "ANCHOR_TOPLEFT")
            GameTooltip:AddLine(self.name, 1, 0.35, 0.3)
            if e.note and e.note ~= "" then GameTooltip:AddLine(e.note, 1, 1, 1, true) end
            if e.added then GameTooltip:AddLine("Added " .. date("%Y-%m-%d", e.added)
                .. (e.from and (" from " .. e.from .. "'s list") or ""), 0.7, 0.7, 0.7) end
            if e.last and e.last > 0 then
                GameTooltip:AddLine(("Last seen %s%s%s"):format(date("%Y-%m-%d %H:%M", e.last),
                    e.zone and (" in " .. e.zone) or "", e.by and (", spotted by " .. e.by) or ""), 0.7, 0.7, 0.7, true)
            end
            GameTooltip:Show()
        end)
        l:SetScript("OnLeave", function() GameTooltip:Hide() end)
        lines[i] = l
        return l
    end

    -- most recently seen first, then most recently added
    local order = {}
    local function Recent(a, b)
        local ea, eb = db.blacklist[a], db.blacklist[b]
        local la, lb = ea.last or 0, eb.last or 0
        if la ~= lb then return la > lb end
        if (ea.added or 0) ~= (eb.added or 0) then return (ea.added or 0) > (eb.added or 0) end
        return a < b
    end

    function HS.BLRefresh()
        if not db or not bp:IsVisible() then return end
        wipe(order)
        for name in pairs(db.blacklist) do order[#order + 1] = name end
        table.sort(order, Recent)
        for i, name in ipairs(order) do
            local e = db.blacklist[name]
            local l = Line(i)
            l.name = name
            l.cells[1]:SetText(name)
            local note = e.note or ""
            if e.from then note = note .. (note ~= "" and " " or "") .. "|cff888888(from " .. e.from .. ")|r" end
            l.cells[2]:SetText(note)
            l.cells[3]:SetText(Ago(e.last) .. ((e.last or 0) > 0 and e.zone and (", " .. e.zone) or ""))
            l.cells[4]:SetText(e.count or 0)
            l:Show()
        end
        for i = #order + 1, #lines do lines[i]:Hide() end
        empty:SetShown(#order == 0)
        count:SetText(#order > 0 and (#order .. (#order == 1 and " player" or " players")) or "")
        child:SetHeight(math.max(20, #order * 24))
    end
    bp:SetScript("OnShow", HS.BLRefresh)

    if settingsCategory and Settings.RegisterCanvasLayoutSubcategory then
        local ok, sub = pcall(Settings.RegisterCanvasLayoutSubcategory, settingsCategory, bp, "Blacklist")
        if ok then HS.blCategory = sub end
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(bp)
    end

    function HS.OpenBlacklist()
        if HS.blCategory and Settings.OpenToCategory then
            Settings.OpenToCategory(HS.blCategory:GetID())
        elseif InterfaceOptionsFrame_OpenToCategory and not settingsCategory then
            InterfaceOptionsFrame_OpenToCategory(bp)
            InterfaceOptionsFrame_OpenToCategory(bp)
        else
            OpenSettings()
        end
    end
end
HS.InitBlacklistPage()

----------------------------------------------------------------------
-- History: every Horde player you met, newest first. One line per
-- encounter (meeting the same player again after the memory time is a
-- new line), the last HIST_MAX kept (shown PER_PAGE at a time), saved per account like the blacklist.
--   db.history[i] = { name, t (time()), zone, level, class, classTag }
----------------------------------------------------------------------
function HS.InitHistory()
    local HIST_MAX = 1000
    local PER_PAGE = 50
    local pageNo = 1

    -- from CheckUnit: start the line for a new encounter, or fill in
    -- level and class once the game hands them out
    function HS.HistNote(e)
        local name = e.name
        if not name or name == "?" or not db.history then return end
        local d = e.details or NO_DETAILS
        local h = e.hist
        if not h then
            local zone = GetZoneText and GetZoneText()
            h = { name = name, t = time(), zone = (Usable(zone) and zone ~= "") and zone or nil }
            e.hist = h
            local list = db.history
            list[#list + 1] = h
            while #list > HIST_MAX do table.remove(list, 1) end
        elseif h.level and h.classTag then
            return
        end
        h.level = h.level or (Usable(d.level) and d.level or nil)
        h.class = h.class or d.class
        h.classTag = h.classTag or d.classTag
        if HS.HistRefresh then HS.HistRefresh() end
    end

    local hp = CreateFrame("Frame")
    hp.name = "History"
    hp.parent = "HordeSense"
    hp:Hide()
    local head = hp:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    head:SetPoint("TOPLEFT", 16, -16)
    head:SetText("HordeSense: History")
    local about = hp:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    about:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -8)
    about:SetWidth(580)
    about:SetJustifyH("LEFT")
    about:SetText("")
    local clear = CreateFrame("Button", nil, hp, "UIPanelButtonTemplate")
    clear:SetSize(120, 24)
    clear:SetPoint("TOPLEFT", about, "BOTTOMLEFT", 0, -12)
    clear:SetText("Clear history")
    StaticPopupDialogs.HORDESENSE_HIST_CLEAR = {
        text = "Clear your HordeSense history (%s lines)? Your blacklist stays.",
        button1 = YES or "Yes", button2 = NO or "No",
        OnAccept = function() wipe(db.history) HS.HistRefresh() end,
        timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
    }
    clear:SetScript("OnClick", function()
        if #db.history > 0 then StaticPopup_Show("HORDESENSE_HIST_CLEAR", #db.history) end
    end)
    local count = hp:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    count:SetPoint("LEFT", clear, "RIGHT", 12, 0)
    -- paging: newest page first
    local nextB = CreateFrame("Button", nil, hp, "UIPanelButtonTemplate")
    nextB:SetSize(70, 22)
    nextB:SetPoint("TOPLEFT", about, "BOTTOMLEFT", 536, -13)
    nextB:SetText("Next")
    local pageText = hp:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    pageText:SetPoint("RIGHT", nextB, "LEFT", -8, 0)
    local prevB = CreateFrame("Button", nil, hp, "UIPanelButtonTemplate")
    prevB:SetSize(70, 22)
    prevB:SetPoint("RIGHT", pageText, "LEFT", -8, 0)
    prevB:SetText("Previous")
    prevB:SetScript("OnClick", function() pageNo = pageNo - 1 HS.HistRefresh(true) end)
    nextB:SetScript("OnClick", function() pageNo = pageNo + 1 HS.HistRefresh(true) end)

    -- columns: when, name, level, class, zone, then the blacklist button
    local COLS = { { "When", 0, 70 }, { "Name", 75, 120 }, { "Level", 200, 40 }, { "Class", 245, 80 },
        { "Zone", 330, 150 } }
    for _, c in ipairs(COLS) do
        local fs = hp:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
        fs:SetPoint("TOPLEFT", about, "BOTTOMLEFT", c[2] + 4, -48)
        fs:SetText(c[1])
    end
    local sf = CreateFrame("ScrollFrame", "HordeSenseHistoryScroll", hp, "UIPanelScrollFrameTemplate")
    sf:SetPoint("TOPLEFT", about, "BOTTOMLEFT", 0, -64)
    sf:SetPoint("BOTTOMRIGHT", hp, "BOTTOMRIGHT", -30, 44)
    -- under the list: sample encounters (two pages) to see the page and
    -- its paging; pressing again removes them
    local testB = CreateFrame("Button", nil, hp, "UIPanelButtonTemplate")
    testB:SetSize(130, 24)
    testB:SetPoint("BOTTOMLEFT", hp, "BOTTOMLEFT", 16, 12)
    testB:SetText("Test history")
    testB:SetScript("OnClick", function() HS.HistTestToggle() end)
    local child = CreateFrame("Frame", nil, sf)
    child:SetSize(610, 20)
    sf:SetScrollChild(child)
    HS.SmoothScroll(sf, 48)
    local empty = child:CreateFontString(nil, "ARTWORK", "GameFontDisable")
    empty:SetPoint("TOPLEFT", 4, -8)
    empty:SetText("Nobody yet. Horde players you meet show up here.")

    local function Ago(t)
        local d = time() - (t or 0)
        if d < 60 then return "just now" end
        if d < 3600 then return math.floor(d / 60) .. "m ago" end
        if d < 86400 then return math.floor(d / 3600) .. "h ago" end
        return math.floor(d / 86400) .. "d ago"
    end

    local lines = {}
    local function Line(i)
        local l = lines[i]
        if l then return l end
        l = CreateFrame("Frame", nil, child)
        l:SetSize(610, 20)
        l:SetPoint("TOPLEFT", 0, -(i - 1) * 22)
        l.bg = l:CreateTexture(nil, "BACKGROUND")
        l.bg:SetAllPoints()
        l.bg:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.04 or 0.08)
        l.cells = {}
        for n, c in ipairs(COLS) do
            local fs = l:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
            fs:SetPoint("LEFT", c[2] + 4, 0)
            fs:SetWidth(c[3])
            fs:SetJustifyH("LEFT")
            fs:SetWordWrap(false)
            l.cells[n] = fs
        end
        l.bl = CreateFrame("Button", nil, l, "UIPanelButtonTemplate")
        l.bl:SetSize(110, 18)
        l.bl:SetPoint("LEFT", 492, 0)
        l.bl:SetScript("OnClick", function(self)
            local name = self:GetParent().name
            if HS.IsKos(name) then HS.BLAskRemove(name) else HS.BLAskNote(name) end
        end)
        l:EnableMouse(true)
        l:SetScript("OnEnter", function(self)
            local h = self.h
            if not h then return end
            GameTooltip:SetOwner(self, "ANCHOR_TOPLEFT")
            GameTooltip:AddLine(h.name, 1, 1, 1)
            GameTooltip:AddLine(date("%Y-%m-%d %H:%M", h.t) .. (h.zone and (" in " .. h.zone) or ""), 0.7, 0.7, 0.7)
            local e = db.blacklist[h.name]
            if e then
                GameTooltip:AddLine(HS.KOS_ICON .. " on your blacklist", 1, 0.3, 0.3)
                if e.note and e.note ~= "" then GameTooltip:AddLine(e.note, 1, 1, 1, true) end
            end
            GameTooltip:Show()
        end)
        l:SetScript("OnLeave", function() GameTooltip:Hide() end)
        lines[i] = l
        return l
    end

    -- toTop: a page change, so start at the top of the new page
    function HS.HistRefresh(toTop)
        if not db or not db.history or not hp:IsVisible() then return end
        local list, total = db.history, #db.history
        local pages = math.max(1, math.ceil(total / PER_PAGE))
        pageNo = math.max(1, math.min(pageNo, pages))
        local first = (pageNo - 1) * PER_PAGE      -- lines skipped, newest first
        local n = math.min(PER_PAGE, total - first)
        pageText:SetText(("Page %d of %d"):format(pageNo, pages))
        if pageNo > 1 then prevB:Enable() else prevB:Disable() end
        if pageNo < pages then nextB:Enable() else nextB:Disable() end
        if toTop == true then sf.glideTo = nil sf:SetVerticalScroll(0) end
        for i = 1, n do
            local h = list[total - first - i + 1]   -- newest first
            local l = Line(i)
            l.h, l.name = h, h.name
            local kos = HS.IsKos(h.name)
            local c = h.classTag and RAID_CLASS_COLORS and RAID_CLASS_COLORS[h.classTag]
            l.cells[1]:SetText(Ago(h.t))
            l.cells[2]:SetText((kos and HS.KOS_ICON or "") .. (c and ("|cff%02x%02x%02x"):format(c.r * 255,
                c.g * 255, c.b * 255) or "|cffffffff") .. h.name .. "|r")
            l.cells[3]:SetText(h.level and (h.level > 0 and h.level or "??") or "")
            l.cells[4]:SetText(h.class or "")
            l.cells[5]:SetText(h.zone or "")
            l.bl:SetText(kos and "Remove from list" or "Add to blacklist")
            l:Show()
        end
        for i = n + 1, #lines do lines[i]:Hide() end
        empty:SetShown(total == 0)
        count:SetText(total > 0 and (total .. (total == 1 and " encounter" or " encounters")) or "")
        child:SetHeight(math.max(20, n * 22))
    end
    hp:SetScript("OnShow", function() pageNo = 1 HS.HistRefresh(true) end)

    if settingsCategory and Settings.RegisterCanvasLayoutSubcategory then
        local ok, sub = pcall(Settings.RegisterCanvasLayoutSubcategory, settingsCategory, hp, "History")
        if ok then HS.histCategory = sub end
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(hp)
    end

    function HS.OpenHistory()
        if HS.histCategory and Settings.OpenToCategory then
            Settings.OpenToCategory(HS.histCategory:GetID())
        elseif InterfaceOptionsFrame_OpenToCategory and not settingsCategory then
            InterfaceOptionsFrame_OpenToCategory(hp)
            InterfaceOptionsFrame_OpenToCategory(hp)
        else
            OpenSettings()
        end
    end
end
HS.InitHistory()


----------------------------------------------------------------------
-- Test data for the Blacklist and History pages (/hs test blacklist,
-- /hs test history, or the pages' Test buttons). Test entries are marked
-- and a second press removes exactly them, never your real ones.
----------------------------------------------------------------------
HS.TEST_PLAYERS = {
    { "Testgorzak", 60, "Rogue", "ROGUE", "camped me at the Crossroads" },
    { "Testurka", 58, "Warrior", "WARRIOR", "ganks lowbies in Ashenvale" },
    { "Testzul", 55, "Shaman", "SHAMAN", "" },
    { "Testmorg", 60, "Warlock", "WARLOCK", "fears into mobs" },
    { "Testgrul", 49, "Hunter", "HUNTER", "" },
}
HS.TEST_ZONES = { "The Barrens", "Ashenvale", "Stranglethorn Vale", "Hillsbrad Foothills", "Tanaris" }

function HS.BLTestToggle()
    local had = false
    for name, e in pairs(db.blacklist) do
        if e.test then db.blacklist[name] = nil had = true end
    end
    if had then
        Print("test players removed from your blacklist")
    else
        local now = time()
        for i, t in ipairs(HS.TEST_PLAYERS) do
            if not db.blacklist[t[1]] then
                db.blacklist[t[1]] = { note = t[5], added = now - i * 86400, count = (6 - i) * 2,
                    last = (i == 5) and 0 or (now - i * i * 1800), zone = HS.TEST_ZONES[i], test = true }
            end
        end
        Print("5 test players added to your blacklist (press Test list again to remove them)")
    end
    if HS.BLRefresh then HS.BLRefresh() end
    if HS.HistRefresh then HS.HistRefresh() end
end

function HS.HistTestToggle()
    local list, kept = db.history, {}
    for _, h in ipairs(list) do if not h.test then kept[#kept + 1] = h end end
    if #kept < #list then
        wipe(list)
        for i, h in ipairs(kept) do list[i] = h end
        Print("test encounters removed from your history")
    else
        -- 70 encounters over the last two days, oldest first: two pages
        local now = time()
        for i = 70, 1, -1 do
            local t = HS.TEST_PLAYERS[(i % #HS.TEST_PLAYERS) + 1]
            list[#list + 1] = { name = t[1], t = now - i * 2400, zone = HS.TEST_ZONES[(i % 5) + 1],
                level = t[2], class = t[3], classTag = t[4], test = true }
        end
        while #list > 1000 do table.remove(list, 1) end
        Print("70 test encounters added to your history (press Test history again to remove them)")
    end
    if HS.HistRefresh then HS.HistRefresh(true) end
end

----------------------------------------------------------------------
-- Slash commands
----------------------------------------------------------------------
SLASH_HORDESENSE1 = "/hordesense"
SLASH_HORDESENSE2 = "/hs"
SlashCmdList.HORDESENSE = function(msg)
    -- blacklist commands keep their case (names and notes)
    local first, rest = (msg or ""):match("^%s*(%S*)%s*(.-)$")
    first = (first or ""):lower()
    if first == "bl" or first == "blacklist" or first == "kos" then
        HS.BLSlash(rest)
        return
    end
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
    elseif cmd == "test" and arg == "kos" then
        HS.RunKosTest()
    elseif cmd == "test" and (arg == "blacklist" or arg == "bl") then
        HS.BLTestToggle()
    elseif cmd == "test" and (arg:match("^graveyard") or arg:match("^gy")) then
        if HS.GY then HS.GY.TestToggle(arg:match("(%d+)")) end
    elseif cmd == "test" and arg == "history" then
        HS.HistTestToggle()
    elseif cmd == "test" then
        RunTest()
    elseif cmd == "debug" then
        RunDebug()
    elseif cmd == "clicks" then
        clickDebug = not clickDebug
        Print("click report " .. (clickDebug and "on: click a row and look at chat" or "off"))
    elseif (cmd == "graveyard" or cmd == "gy") and arg == "debug" then
        if HS.GY then HS.GY.DebugToggle() end
    elseif (cmd == "graveyard" or cmd == "gy") and arg:match("^visit") then
        local who = (msg or ""):match("[Vv][Ii][Ss][Ii][Tt]%s+(%S+)")
        if HS.GY and who then HS.GY.Visit(who) else Print("/hs gy visit Name") end
    elseif cmd == "graveyard" or cmd == "gy" then
        if HS.OpenGraveyard then HS.OpenGraveyard() end
    elseif cmd == "history" or cmd == "log" then
        if HS.OpenHistory then HS.OpenHistory() end
    elseif cmd == "config" or cmd == "options" then
        OpenSettings()
    else
        Print("/hs on | off | sound | chat | test | test party | test targeted | test kos | test blacklist | test history | test graveyard [level] | history | gy | gy visit Name | gy debug | config | debug | faction horde or alliance")
        Print("blacklist: /hs bl | bl add [Name] [note] | bl remove [Name] | bl list | bl send | bl clear")
        Print(("status: %s, sound %s, counting %s"):format(
            db.enabled and "on" or "off", db.sound and "on" or "off", db.faction))
    end
end
