local ADDON, ns = ...
local HS = ns.HS
local db
ns.OnDB(function(d) db = d end)
local ApplyBackground, ApplyPartyDrivers, ApplyScale, DEFAULTS, Gradient, NO_DETAILS, Print, PruneSeen, RestoreBarPosition, Safe, UpdateBar, Usable, animRows, levelHex, seen = ns.ApplyBackground, ns.ApplyPartyDrivers, ns.ApplyScale, ns.DEFAULTS, ns.Gradient, ns.NO_DETAILS, ns.Print, ns.PruneSeen, ns.RestoreBarPosition, ns.Safe, ns.UpdateBar, ns.Usable, ns.animRows, ns.levelHex, ns.seen
local HasSurname, UnitFull = ns.HasSurname, ns.UnitFull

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
    local wait = SOUND_GAP - (GetTime() - ns.lastSound)
    if wait <= 0 then
        pendingSounds = pendingSounds - 1
        ns.lastSound = GetTime()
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
    -- and keep a full name: a read that came without the surname must not
    -- turn "Gorzak Skull" back into "Gorzak", who could be someone else
    if not e.name or e.name == "?" then
        e.name = name or "?"
    elseif name and name ~= "?" and name ~= e.name and not (HasSurname(e.name) and not HasSurname(name)) then
        local old = e.name
        e.name = name
        ns.Renamed(old, name)
    end
    e.last = now
    if unit then e.unit = unit plateOwner[unit] = guid else e.lastTarget = now end

    if isNew then
        ns.flashAt = now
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
    local faction, guid, name = UnitFactionGroup(unit), UnitGUID(unit), UnitFull(unit)
    if not Usable(faction) or not Usable(guid) then return end
    if faction ~= db.faction then return end
    Alert(guid, name or "?", isPlate and unit or nil)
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
            -- (on Forever, also until the surname has been read)
            if not (e and e.unit == unit and e.details and e.details.level and e.details.classTag
                and (not ns.hasSurnames or (e.name and HasSurname(e.name)))) then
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
-- Its helpers stay inside this do-block.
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
        -- kills, deaths, graveyard and rating: per character (Core.lua)
        ns.SplitCharDB(HordeSenseDB)
        ns.SetDB(HordeSenseDB)
        -- not in DEFAULTS, so "Reset to default settings" never empties it
        if type(db.blacklist) ~= "table" then db.blacklist = {} end
        if type(db.history) ~= "table" then db.history = {} end
        if type(db.quiet) ~= "table" then db.quiet = {} end
        -- a hand-edited file: a zone entry is a table of places or nothing
        for zone, z in pairs(db.quiet) do
            if type(z) ~= "table" then db.quiet[zone] = nil end
        end
        db.gyChat, db.gyQuiet, db.gyButton, db.gyShare = nil, nil, nil, nil   -- removed graveyard options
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
            -- totals from before 2.7.0 that no character has claimed yet
            if not HS.claimAsked then
                HS.claimAsked = true
                C_Timer.After(6, function() HS.AskClaim(false) end)
            end
            C_Timer.After(1, function()
                -- the zone's name may not have been there yet when the world
                -- loaded: look again, for the quiet places
                local was = HS.On()
                HS.CheckInstance()
                if HS.On() ~= was then
                    ApplyPartyDrivers()
                    UpdateBar()
                end
                if InCombatLockdown() then return end
                -- put the counter back on its saved spot (the game may have
                -- moved it from an old layout file); never save here, so a
                -- spot the screen edge pushed it to while loading isn't kept
                RestoreBarPosition()
                ns.PlacePartyFrame()
            end)
        end
    elseif event == "PLAYER_UPDATE_RESTING" or event == "ZONE_CHANGED"
        or event == "ZONE_CHANGED_NEW_AREA" or event == "ZONE_CHANGED_INDOORS" then
        -- walked into or out of a town: pause or resume
        if not db then return end
        local was = HS.On()
        HS.CheckInstance()
        if HS.On() ~= was then
            ApplyPartyDrivers()   -- out of combat now, or when combat ends
            UpdateBar()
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
for _, e in ipairs({ "PLAYER_UPDATE_RESTING", "ZONE_CHANGED", "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED_INDOORS" }) do
    pcall(HS.RegisterEvent, HS, e)
end

-- shared with the files loaded after this one
ns.Alert = Alert
ns.QueueSounds = QueueSounds
