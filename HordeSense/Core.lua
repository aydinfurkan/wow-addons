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
--
-- The addon is split into files, loaded in .toc order, that share the
-- namespace table the game hands each file (local ADDON, ns = ...):
--   Core       saved settings, pause state, who is near, shared sightings
--   Bar        the counter and its list
--   Party      counter size, party target buttons, nameplate numbers
--   Detect     nameplate scanning, alerts, "targeted by", game events
--   Share      group messages and minimap markers
--   Blacklist  KOS list and its alerts
--   Options / Pages   settings, Blacklist and History pages
--   Commands   test and debug helpers, slash commands
--   Graveyard  kills and deaths, the graveyard window and visits
--   Leaderboard  guild, friends and group ranked by kills
-- Each file has its own "local db", filled at ADDON_LOADED by ns.SetDB.

local ADDON, ns = ...
local HS = CreateFrame("Frame", "HordeSenseFrame")
ns.HS = HS
-- every file keeps its own "local db": ns.SetDB fills them all at ADDON_LOADED
local dbSetters = {}
function ns.OnDB(f) dbSetters[#dbSetters + 1] = f end
function ns.SetDB(d) for _, f in ipairs(dbSetters) do f(d) end end

----------------------------------------------------------------------
-- Per character (2.7.0): kills, deaths, the graveyard and the rating
-- belong to the character that earned them. Before, they sat in the
-- account-wide HordeSenseDB, so every alt showed (and sent to the
-- leaderboard) the main's kills. They now live in HordeSenseCharDB, saved
-- per character. HordeSenseDB hands these keys over to it, so the rest of
-- the code keeps reading and writing db.graves, db.gyKills and so on.
--
-- The old account-wide totals belong to one character, but the addon
-- can't tell which. They wait in db.unclaimed until a character says
-- "these are mine" (a popup at login, or /hs claim).
----------------------------------------------------------------------
ns.CHAR_KEYS = {
    graves = true, gyKills = true, gyAssists = true, gyDeaths = true, gySeen = true,
    gyCandles = true, gyOpenedAt = true, rating = true, ratingFights = true,
    ratingRecent = true, lbWeek = true,
}
local CHAR_KEYS = ns.CHAR_KEYS
local charDB
function ns.CharDB() return charDB end
function ns.SplitCharDB(acct)
    if type(HordeSenseCharDB) ~= "table" then HordeSenseCharDB = {} end
    charDB = HordeSenseCharDB
    local char = charDB
    -- move what is still stored account-wide aside, for one character to claim
    local old = type(rawget(acct, "unclaimed")) == "table" and rawget(acct, "unclaimed") or nil
    for k in pairs(CHAR_KEYS) do
        local v = rawget(acct, k)
        if v ~= nil then
            old = old or {}
            if old[k] == nil then old[k] = v end
            rawset(acct, k, nil)
        end
    end
    -- nothing worth asking about: an empty graveyard
    if old and not next(type(old.graves) == "table" and old.graves or {})
        and (tonumber(old.gyKills) or 0) + (tonumber(old.gyAssists) or 0) + (tonumber(old.gyDeaths) or 0) == 0 then
        old = nil
    end
    rawset(acct, "unclaimed", old)
    setmetatable(acct, {
        __index = function(_, k) if CHAR_KEYS[k] then return char[k] end end,
        __newindex = function(t, k, v) if CHAR_KEYS[k] then char[k] = v else rawset(t, k, v) end end,
    })
end

-- the old account-wide totals, if no character has claimed them yet
function ns.Unclaimed(acct)
    local old = acct and rawget(acct, "unclaimed")
    return type(old) == "table" and old or nil
end

-- this character takes the old totals, added to what it counted since 2.7.0
function ns.ClaimOld(acct)
    local old, char = ns.Unclaimed(acct), charDB
    if not old or not char then return false end
    local graves = type(char.graves) == "table" and char.graves or {}
    for name, e in pairs(type(old.graves) == "table" and old.graves or {}) do
        local mine = graves[name]
        if type(mine) == "table" and type(e) == "table" then
            for _, f in ipairs({ "k", "a", "d" }) do e[f] = (tonumber(e[f]) or 0) + (tonumber(mine[f]) or 0) end
            e.last = math.max(tonumber(e.last) or 0, tonumber(mine.last) or 0)
        end
        graves[name] = e
    end
    char.graves = graves
    for _, f in ipairs({ "gyKills", "gyAssists", "gyDeaths" }) do
        char[f] = (tonumber(old[f]) or 0) + (tonumber(char[f]) or 0)
    end
    char.gySeen = math.max(tonumber(old.gySeen) or 1, tonumber(char.gySeen) or 1)
    char.gyOpenedAt = math.max(tonumber(old.gyOpenedAt) or 0, tonumber(char.gyOpenedAt) or 0)
    if type(old.gyCandles) == "table" then
        local c = type(char.gyCandles) == "table" and char.gyCandles or {}
        for who, t in pairs(old.gyCandles) do if not c[who] then c[who] = t end end
        char.gyCandles = c
    end
    if type(old.ratingRecent) == "table" and type(char.ratingRecent) ~= "table" then
        char.ratingRecent = old.ratingRecent
    end
    -- the old rating, moved by what this character won or lost since; with
    -- none saved, it is worked out again from the merged graveyard
    local START = HS.Rating and HS.Rating.START or 1000
    if type(old.rating) == "number" then
        char.rating = math.max(0, old.rating + ((type(char.rating) == "number") and (char.rating - START) or 0))
        char.ratingFights = (tonumber(old.ratingFights) or 0) + (tonumber(char.ratingFights) or 0)
    else
        char.rating, char.ratingFights = nil, nil
    end
    char.lbWeek = nil
    rawset(acct, "unclaimed", nil)
    return true
end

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
    hideTown = true,        -- pause it in towns and inns (rest areas, sanctuaries)
    kosAlert = true,        -- KOS banner + sound when a blacklisted player is near
    kosSoundId = 8459,      -- sound for that banner: PvP queue pop (0 = none)
    partyAlert = true,      -- sound when my party spots a new Horde player (off: party sightings are silent, KOS too)
    partyAlertSoundId = 6674,    -- sound for that: bell toll (0 = none)
    gyTrack = true,         -- count kills and deaths for the graveyard (Graveyard.lua)
    gyScale = 1.2,          -- graveyard window size
    lbShare = true,         -- send my kill/death totals to the leaderboard (Leaderboard.lua)
    lbGlobal = true,        -- realm-wide leaderboard: join the hidden HordeSenseBoard channel
    lbScope = "all",        -- the board shows "all" (realm) or "mine" (guild & friends)
}

local db
ns.OnDB(function(d) db = d end)
-- paused for where I am: a dungeon or raid, or a town (each has its own
-- switch), or a place I marked as quiet myself
function HS.Paused()
    if not db then return false end
    return (db.hideInstance and HS.inDungeon) or (db.hideTown and HS.inTown) or HS.inQuiet or false
end
-- on, and not paused for where I am
function HS.On()
    return db and db.enabled and not HS.Paused() and true or false
end
-- where am I? Dungeon or raid (checked on every loading screen), or a town:
-- a rest area (city, town or inn) or a sanctuary, or a place on my quiet
-- list (checked on every zone or rest change). Battlegrounds and arenas
-- are never paused.
----------------------------------------------------------------------
-- Quiet places. The game only tells an addon about rest areas and
-- sanctuaries: a small town without an inn or a neutral town looks like
-- open land. So the player marks those places (/hs quiet) and HordeSense
-- pauses there, as it does in a town. Saved per account:
--   db.quiet[zone][place] = true, place "*" for the whole zone
-- by the names the game shows, so a list made in one language does not
-- match in another.
----------------------------------------------------------------------
local function Text(f)
    if not f then return nil end
    local ok, v = pcall(f)
    -- Usable() is defined further down; the same check here
    if not ok or v == nil or (issecretvalue and issecretvalue(v)) or type(v) ~= "string" or v == "" then return nil end
    return v
end
-- the zone and the named place in it I am standing in (place nil on open land)
function HS.QuietWhere()
    local zone = Text(GetRealZoneText) or Text(GetZoneText)
    local place = Text(GetSubZoneText)
    if place == zone then place = nil end
    return zone, place
end
function HS.IsQuietHere()
    local list = db and db.quiet
    if type(list) ~= "table" then return false end
    local zone, place = HS.QuietWhere()
    local z = zone and list[zone]
    if type(z) ~= "table" then return false end
    return (z["*"] or (place and z[place])) and true or false
end

function HS.CheckInstance()
    local inside, kind = IsInInstance()
    HS.inDungeon = inside and (kind == "party" or kind == "raid") or false
    local resting = IsResting and IsResting() or false
    local pvp = GetZonePVPInfo and GetZonePVPInfo()
    HS.inTown = not inside and (resting or pvp == "sanctuary") and true or false
    HS.inQuiet = not inside and HS.IsQuietHere()
end
local seen = {}         -- guid -> { name, last, unit (nameplate token or nil), fake }
ns.lastSound = 0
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

----------------------------------------------------------------------
-- Names. Forever characters carry a surname and many share a first name
-- ("Gorzak Skull", "Gorzak Axe"): a player is told apart by the full
-- name. UnitName hands it out in two parts, the first name and then the
-- surname; on other clients that second part is the realm of a player
-- from another realm, so it is only read as a surname on Forever: its
-- interface number (16xxx), or my own name coming with a second part,
-- which no other client gives for the player.
----------------------------------------------------------------------
local function Surnames()
    if ns.hasSurnames ~= nil then return ns.hasSurnames end
    local toc = GetBuildInfo and select(4, GetBuildInfo())
    if type(toc) == "number" and toc >= 16000 and toc < 20000 then ns.hasSurnames = true return true end
    if not UnitName then return false end
    local name, second = UnitName("player")
    -- hidden for now (combat): ask again next time
    if not Usable(name) or not Usable(second) then return false end
    ns.hasSurnames = (type(second) == "string" and second ~= "") or (type(name) == "string" and name:find(" ", 1, true) ~= nil)
    return ns.hasSurnames
end

-- "Gorzak Skull" for a unit: the first name alone while the surname is
-- unknown (or on a client without surnames), nil while the name is hidden
local function UnitFull(unit)
    local ok, name, second = pcall(UnitName, unit)
    if not ok or not Usable(name) or type(name) ~= "string" or name == "" then return nil end
    if name:find(" ", 1, true) then return name end   -- already complete
    if Surnames() and Usable(second) and type(second) == "string" and second ~= "" then
        return name .. " " .. second
    end
    return name
end

local function First(name) return name and (name:match("^(%S+)%s") or name) end
local function HasSurname(name) return name ~= nil and name:find("%S%s+%S") ~= nil end
-- The same player? Full names must be equal. A name without a surname
-- (an older HordeSense in the group, a surname the game kept hidden)
-- still matches by first name: it is all that is known about them.
local function SameName(a, b)
    if not a or not b then return false end
    if a == b then return true end
    if HasSurname(a) and HasSurname(b) then return false end
    return First(a) == First(b)
end

-- A player's surname can arrive after the first sighting. Tables keyed by
-- name register here to move the old key to the new one, so the player
-- stays one player (no second alert, no leftover row).
ns.renameHooks = {}
local function Renamed(old, new)
    if not old or not new or old == new then return end
    for _, f in ipairs(ns.renameHooks) do f(old, new) end
end
ns.Renamed = Renamed
local function MoveKey(t, old, new)
    if t[old] ~= nil then
        if t[new] == nil then t[new] = t[old] end
        t[old] = nil
    end
end
ns.MoveKey = MoveKey

-- A set of names that answers "is this player in it?" the SameName way.
local NameSet = {}
NameSet.__index = NameSet
local function NewNameSet() return setmetatable({ full = {}, first = {}, bare = {} }, NameSet) end
function NameSet:add(name)
    if not name then return end
    self.full[name] = true
    if HasSurname(name) then self.first[First(name)] = true else self.bare[name] = true end
end
function NameSet:has(name)
    if not name then return false end
    if self.full[name] then return true end
    if HasSurname(name) then return self.bare[First(name)] or false end
    return self.first[name] or false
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
ns.renameHooks[#ns.renameHooks + 1] = function(old, new) MoveKey(HS.mineAt, old, new) end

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
-- don't go in the group "+N" (or get a marker). A NameSet: ask it with
-- mine:has(name), add to it with mine:add(name).
local function MyNames()
    local mine, now = NewNameSet(), GetTime()
    for _, e in pairs(seen) do
        if e.unit or e.fake or (e.lastTarget and now - e.lastTarget <= 0.5) then
            if e.name then mine:add(e.name) HS.mineAt[e.name] = now end
        end
    end
    -- A player I just lost sight of stays "mine" until a group report
    -- arrives that was sent after that. An older report is the same sighting
    -- I already had (the sender's next message, within 2-4 seconds, drops or
    -- confirms them), so it must not pop up as a new orange "P" row.
    for nm, t in pairs(HS.mineAt) do
        if not mine.full[nm] then
            if now - t > REMOTE_TTL then
                HS.mineAt[nm] = nil
            else
                local fresh = false
                for _, r in pairs(remote) do
                    if r.t > t + 0.5 then
                        for _, n in ipairs(r.names) do if SameName(n, nm) then fresh = true break end end
                        if fresh then break end
                    end
                end
                if not fresh then mine:add(nm) end
            end
        end
    end
    return mine
end

-- Every shared name that is not in the set yet: f(sighting, name), and the
-- name joins the set unless f returns false. Full names go first, then
-- the first names older versions send, so "Kat" from one member is the
-- "Kat Lo" another reported whichever message came last.
local function EachNewShared(mine, f)
    local list = RemoteList()
    for pass = 1, 2 do
        for _, r in ipairs(list) do
            for _, nm in ipairs(r.names) do
                if HasSurname(nm) == (pass == 1) and not mine:has(nm) then
                    if f(r, nm) ~= false then mine:add(nm) end
                end
            end
        end
    end
end

local function RemoteNames()
    if not db or not db.showShared or not next(remote) then return 0 end
    local count = 0
    EachNewShared(MyNames(), function(r, n)
        local st = r.stats and r.stats[n]
        if st and st.hp == 0 then return false end
        count = count + 1
    end)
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
            if not mine:has(nm) and not (st and st.hp == 0) then
                -- heard before under the first name (an older version's
                -- report): the same player, not a new one
                local key = nm
                if not HS.partyHeard[nm] then
                    for k in pairs(HS.partyHeard) do
                        if SameName(k, nm) then key = k break end
                    end
                end
                local last = HS.partyHeard[key]
                if not last or now - last > db.memory then fresh = fresh + 1 end
                if key ~= nm and HasSurname(nm) then HS.partyHeard[key] = nil key = nm end
                HS.partyHeard[key] = now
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
    local alive = 0
    EachNewShared(MyNames(), function(r, nm)
        local st = r.stats and r.stats[nm]
        if st and st.hp == 0 then return false end
        alive = alive + 1
        if st and st.level then list[#list + 1] = { details = { level = st.level } } end
    end)
    return alive
end

-- "Gorzak" from a chat line or the game's player cache -> "Gorzak Skull"
-- when exactly one player we have seen carries that first name. With two
-- of them (or none) the name stays as it came.
local function FullOf(name)
    if type(name) ~= "string" or HasSurname(name) then return name end
    local found
    for _, e in pairs(seen) do
        local n = e.name
        if n and not e.fake and HasSurname(n) and First(n) == name then
            if found and found ~= n then return name end
            found = n
        end
    end
    return found or name
end
ns.FullOf = FullOf
HS.FullOf, HS.SameName, HS.First, HS.HasSurname = FullOf, SameName, First, HasSurname

-- shared with the files loaded after this one
ns.DEFAULTS = DEFAULTS
ns.EachNewShared = EachNewShared
ns.First = First
ns.GRACE = GRACE
ns.HasSurname = HasSurname
ns.NewNameSet = NewNameSet
ns.SameName = SameName
ns.UnitFull = UnitFull
ns.MyNames = MyNames
ns.NearbyList = NearbyList
ns.Print = Print
ns.PruneSeen = PruneSeen
ns.RemoteList = RemoteList
ns.RemoteNames = RemoteNames
ns.Safe = Safe
ns.Usable = Usable

-- Who am I? Forever characters can have a surname: the game tells the
-- addon "Candle", but my own addon messages come back from "Candle Burner".
-- The full name is learned from the echo of my own leaderboard message
-- (Leaderboard.lua) and kept in db.myFullNames[first name].
local myFirst, myFull
local function Base(n) return type(n) == "string" and n:match("^[^-]+") or nil end
local function MyFirst()
    if myFirst then return myFirst end
    local n = UnitName and UnitName("player")
    -- read once: in combat Forever can hide it
    if Usable(n) and type(n) == "string" and n ~= "" then myFirst = Base(n) end
    return myFirst
end
ns.MyFirstName = MyFirst
-- my full name when known, else the one the game gives
function ns.MyName()
    local first = MyFirst()
    if not myFull and first and db and type(db.myFullNames) == "table" then myFull = db.myFullNames[first] end
    return myFull or first
end
function ns.LearnMyName(full)
    full = Base(full)
    local first = MyFirst()
    if not full or not first or full == first or not db then return end
    myFull = full
    db.myFullNames = type(db.myFullNames) == "table" and db.myFullNames or {}
    db.myFullNames[first] = full
end
-- is this name (a message's sender, a saved entry) me?
function ns.IsMe(name)
    local k = Base(name)
    if not k then return false end
    k = k:lower()
    local first, full = MyFirst(), ns.MyName()
    return (first and k == first:lower()) or (full and k == full:lower()) or false
end
HS.IsMe = ns.IsMe
-- "Candle Burner" when I am "Candle": maybe me, check with what was sent
function ns.MaybeMe(name)
    local k, first = Base(name), MyFirst()
    return k and first and k:lower():sub(1, #first + 1) == first:lower() .. " " or false
end
ns.remote = remote
ns.seen = seen
