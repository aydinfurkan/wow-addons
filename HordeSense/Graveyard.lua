-- HordeSense graveyard: a pixel-art graveyard window. Every Horde player
-- you fought gets a grave labelled "kills / deaths" (how often you killed
-- them / how often they killed you). The graveyard levels up from 1 to 100
-- with your total kills: level L needs L*L kills (level 100 = 10,000), and
-- every level adds a new decoration.
--
-- WoW Forever does not let addons read the combat log, so kills and deaths
-- are worked out from what addons can see:
--   kills:  the game's "X dies, honorable kill" message, or an enemy player
--           you were targeting who dies in front of you (seen dead for 3
--           seconds, so a hunter's Feign Death doesn't count);
--   deaths: when you die, the Horde player who was targeting you at that
--           moment (the one on you longest if there were several).
-- Saved per character (2.7.0) as db.graves (name -> { k, d, ... }), see
-- ns.SplitCharDB in Core.lua.

local HS = HordeSenseFrame
if not HS or not HS.GY_ART then return end
local ART = HS.GY_ART
local TEX = "Interface\\AddOns\\HordeSense\\Graveyard"
local PX = 2                    -- screen units per art pixel
local SW, SH = 320, 200         -- the scene, in art pixels
local HEAD = 60                 -- header height
local EDGE = 6
local FONT = "Fonts\\FRIZQT__.TTF"
local MAX_LEVEL = 100
local GY = {}
HS.GY = GY

local function DB() return HS.DB and HS.DB() end
local function Usable(v) return HS.Usable(v) end

function GY.Data()
    local db = DB()
    if not db then return nil end
    if type(db.graves) ~= "table" then db.graves = {} end
    db.gyKills = tonumber(db.gyKills) or 0
    db.gyAssists = tonumber(db.gyAssists) or 0
    db.gyDeaths = tonumber(db.gyDeaths) or 0
    -- an old bug could put my own name in the graveyard: take it out again
    local me = UnitName and UnitName("player")
    local self = me and db.graves[me]
    if self then
        db.gyKills = math.max(0, db.gyKills - (self.k or 0))
        db.gyAssists = math.max(0, db.gyAssists - (self.a or 0))
        db.gyDeaths = math.max(0, db.gyDeaths - (self.d or 0))
        db.graves[me] = nil
    end
    return db
end

----------------------------------------------------------------------
-- Totals from before 2.7.0 (kept for the whole account): one character
-- claims them, see ns.SplitCharDB in Core.lua
----------------------------------------------------------------------
local ns = select(2, ...)
local function OldSummary(old)
    local k = (tonumber(old.gyKills) or 0) + (tonumber(old.gyAssists) or 0)
    return ("%d kills, %d deaths"):format(k, tonumber(old.gyDeaths) or 0)
end
function GY.Claim()
    local db = DB()
    if not (db and ns.ClaimOld(db)) then return false end
    HS.Print("the saved kills and deaths are now this character's")
    if HS.Rating then HS.Rating.Get() end
    GY.Refresh()
    if HS.LB and HS.LB.Update then pcall(HS.LB.Update) end
    return true
end
StaticPopupDialogs.HORDESENSE_CLAIM = {
    text = "HordeSense now keeps kills, deaths, the graveyard and rating for each character.\n\n"
        .. "Your saved totals (%s) were counted before. Are they this character's?",
    button1 = "Yes, mine", button2 = "No",
    OnAccept = function() GY.Claim() end,
    OnCancel = function(_, _, reason)
        if reason == "clicked" and ns.CharDB() then ns.CharDB().oldNotMine = true end
    end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}
-- force: /hs claim (asks again even after "No")
function HS.AskClaim(force)
    local db = DB()
    local old = db and ns.Unclaimed(db)
    if not old then
        if force then HS.Print("there are no older totals to claim") end
        return
    end
    local char = ns.CharDB()
    if not force and char and char.oldNotMine then return end
    StaticPopup_Show("HORDESENSE_CLAIM", OldSummary(old))
end

-- an enemy player: one HordeSense saw as an enemy, or of the watched faction's races
local HORDE_RACES = { Orc = true, Scourge = true, Undead = true, Tauren = true, Troll = true, BloodElf = true,
    Goblin = true }
function GY.IsEnemyPlayer(guid)
    if guid == UnitGUID("player") then return false end
    local e = HS.seen and HS.seen[guid]
    if e and not e.fake then return true end
    if not GetPlayerInfoByGUID then return false end
    local ok, _, _, _, race = pcall(GetPlayerInfoByGUID, guid)
    if not ok or not HS.Usable(race) or type(race) ~= "string" then return false end
    local db = DB()
    return (HORDE_RACES[race] and "Horde" or "Alliance") == (db and db.faction or "Horde")   -- the faction watched
end

-- level from total kills: level L at L*L kills, 100 at 10,000
function GY.Level(kills)
    local l = math.floor(math.sqrt(math.max(0, kills or 0)) + 1e-9)
    return math.max(1, math.min(MAX_LEVEL, l))
end
function GY.KillsFor(level) return level * level end

----------------------------------------------------------------------
-- What each level adds: { sprite, x, y (bottom centre, art pixels),
-- layer, name }. Layers: sky, far (behind the fence), mid (fence line),
-- side (the left and right edges), front (the bottom row), fx (moving).
----------------------------------------------------------------------
local UNLOCKS = {
    { "gate",       160, 98,  "mid",   "Iron gate" },               -- 1
    { "candle",      12, 199, "front", "Candle" },
    { "fence",      133, 97,  "mid",   "Fence" },
    { "fence",      187, 97,  "mid",   "Fence" },
    { "crow",       146, 67,  "mid",   "Crow on the gate" },        -- 5
    { "mushroom",    40, 199, "front", "Mushroom" },
    { "fence",      117, 97,  "mid",   "Fence" },
    { "lantern",    306, 152, "side",  "Lantern" },
    { "fence",      203, 97,  "mid",   "Fence" },
    { "tree",        34, 93,  "far",   "Dead tree" },               -- 10
    { "pumpkin",    290, 199, "front", "Pumpkin" },
    { "fence",      101, 97,  "mid",   "Fence" },
    { "skulls",      70, 199, "front", "Pile of skulls" },
    { "fence",      219, 97,  "mid",   "Fence" },
    { "bat",         90, 30,  "fx",    "Bat" },                     -- 15
    { "candle",     250, 199, "front", "Candle" },
    { "fence",       85, 97,  "mid",   "Fence" },
    { "bush",       131, 92,  "far",   "Dead bush" },
    { "fence",      235, 97,  "mid",   "Fence" },
    { "mausoleum",   80, 92,  "far",   "Mausoleum" },               -- 20
    { "wisp",       120, 150, "fx",    "Wisp" },
    { "fence",       69, 97,  "mid",   "Fence" },
    { "shovel",      14, 152, "side",  "Shovel" },
    { "fence",      251, 97,  "mid",   "Fence" },
    { "chapel",     160, 91,  "far",   "Chapel" },                  -- 25
    { "torch",       12, 126, "side",  "Torch" },
    { "fence",       53, 97,  "mid",   "Fence" },
    { "crow",       236, 83,  "mid",   "Crow on the fence" },
    { "fence",      267, 97,  "mid",   "Fence" },
    { "belltower",  246, 93,  "far",   "Bell tower" },              -- 30
    { "fireflies",    0, 0,   "fx",    "Fireflies" },
    { "fence",       37, 97,  "mid",   "Fence" },
    { "mushrooms",  120, 199, "front", "Mushroom ring" },
    { "fence",      283, 97,  "mid",   "Fence" },
    { "ghost",       60, 140, "fx",    "Ghost" },                   -- 35
    { "bones",      200, 199, "front", "Bones" },
    { "fence",       21, 97,  "mid",   "Fence" },
    { "coffin",     308, 122, "side",  "Leaning coffin" },
    { "fence",      299, 97,  "mid",   "Fence" },
    { "angel",      206, 93,  "far",   "Stone angel" },             -- 40
    { "fog",          0, 0,   "fx",    "Graveyard fog" },
    { "candle",     150, 199, "front", "Candle" },
    { "fence",        5, 97,  "mid",   "Fence" },
    { "well",       116, 93,  "far",   "Old well" },
    { "bat",        230, 44,  "fx",    "Another bat" },             -- 45
    { "hand",       306, 185, "side",  "Restless hand" },
    { "fence",      315, 97,  "mid",   "Fence" },
    { "pumpkin",     96, 199, "front", "Pumpkin" },
    { "star_big",    40, 22,  "sky",   "Bright star" },
    { "reaper",     276, 93,  "far",   "Reaper statue" },           -- 50
    { "cauldron",   232, 199, "front", "Witch's cauldron" },
    { "star",       120, 14,  "sky",   "Star" },
    { "web",         64, 78,  "mid",   "Cobweb" },
    { "candle",     166, 199, "front", "Candle" },
    { "fireflies",    0, 0,   "fx",    "More fireflies" },          -- 55
    { "crow",       100, 82,  "mid",   "Another crow" },
    { "sign",       308, 199, "front", "RIP sign" },
    { "shooting",     0, 0,   "fx",    "Shooting star" },
    { "mushroom",    56, 199, "front", "Mushroom" },
    { "tree",       304, 93,  "far",   "Second dead tree" },        -- 60
    { "wisp",       260, 120, "fx",    "Second wisp" },
    { "skulls",     216, 199, "front", "Skulls" },
    { "star",       196, 12,  "sky",   "Star" },
    { "ghost",      236, 146, "fx",    "Second ghost" },
    { "candle",      84, 199, "front", "Candle" },                  -- 65
    { "bat",        160, 22,  "fx",    "Third bat" },
    { "torch",       14, 178, "side",  "Second torch" },
    { "pumpkin",    136, 199, "front", "Pumpkin" },
    { "star",       300, 52,  "sky",   "Star" },
    { "crow",       284, 82,  "mid",   "Crow" },                    -- 70
    { "fireflies",    0, 0,   "fx",    "Firefly swarm" },
    { "bones",      108, 199, "front", "Bones" },
    { "star_big",   222, 18,  "sky",   "Bright star" },
    { "mushroom",   182, 199, "front", "Mushroom" },
    { "banner",     128, 98,  "mid",   "Captured Alliance banner" }, -- 75
    { "wisp",        40, 120, "fx",    "Third wisp" },
    { "candle",     266, 199, "front", "Candle" },
    { "star",        80, 8,   "sky",   "Star" },
    { "skulls",      14, 107, "side",  "Skulls" },
    { "lantern",    192, 199, "front", "Lantern" },                 -- 80
    { "bat",         50, 50,  "fx",    "Fourth bat" },
    { "fireflies",    0, 0,   "fx",    "Fireflies" },
    { "star",       160, 40,  "sky",   "Star" },
    { "hand",        26, 199, "front", "Restless hand" },
    { "ghost",      150, 120, "fx",    "Third ghost" },             -- 85
    { "pumpkin",    280, 199, "front", "Pumpkin" },
    { "shooting",     0, 0,   "fx",    "More shooting stars" },
    { "star",        18, 44,  "sky",   "Star" },
    { "crow",       316, 82,  "mid",   "Crow" },
    { "cauldron",    68, 199, "front", "Second cauldron" },         -- 90
    { "star_big",   300, 12,  "sky",   "Bright star" },
    { "wisp",       200, 160, "fx",    "Fourth wisp" },
    { "candle",     244, 199, "front", "Candle" },
    { "fireflies",    0, 0,   "fx",    "Firefly cloud" },
    { "banner",     192, 98,  "mid",   "Second Alliance banner" },  -- 95
    { "ghost",       30, 160, "fx",    "Fourth ghost" },
    { "star",       250, 6,   "sky",   "Star" },
    { "bat",        280, 30,  "fx",    "Bat swarm" },
    { "fog",          0, 0,   "fx",    "Thick fog" },
    { "bloodmoon",  262, 32,  "sky",   "Blood moon" },              -- 100
}
GY.UNLOCKS = UNLOCKS

----------------------------------------------------------------------
-- Every 10th level is an era: a big set piece and a new sky. mood is a
-- tint over the sky and the far hills; items are { sprite, x, y, layer }.
----------------------------------------------------------------------
local ERAS = {
    [10] = { mood = { 0.86, 0.92, 1 },
        { "far_crosses", 56, 93, "far", enter = "rise" }, { "far_crosses", 264, 93, "far", enter = "rise" } },
    [20] = { mood = { 0.92, 0.82, 1 },
        { "castle", 34, 95, "far", enter = "rise" } },
    [30] = { mood = { 0.96, 0.84, 0.74 },     -- war camp
        { "warbanner", 22, 97, "mid", enter = "rise" }, { "warbanner", 62, 97, "mid", enter = "rise" },
        { "warbanner", 108, 97, "mid", enter = "rise" }, { "warbanner", 212, 97, "mid", enter = "rise" },
        { "warbanner", 258, 97, "mid", enter = "rise" }, { "warbanner", 298, 97, "mid", enter = "rise" },
        { "brazier", 128, 101, "mid", enter = "fade" }, { "brazier", 192, 101, "mid", enter = "fade" } },
    [40] = { mood = { 0.82, 0.84, 0.88 },
        { "dragonskull", 212, 96, "far", enter = "rise" } },
    [50] = { mood = { 0.8, 1, 0.94 },
        { "aurora", 150, 52, "sky", enter = "fade" } },
    [60] = { mood = { 1, 0.86, 0.72 },
        { "comet", 150, 34, "sky", enter = "streak", scale = 2 } },
    [70] = { mood = { 0.68, 0.7, 0.86 },
        { "clouds", 85, 20, "sky", enter = "descend" }, { "clouds", 240, 18, "sky", enter = "descend" },
        { "bolt", 120, 80, "sky" } },
    [80] = { mood = { 0.8, 0.88, 0.78 },      -- the dead rise
        { "risen", 22, 96, "far", enter = "rise", scale = 2 }, { "risen", 58, 95, "far", enter = "rise", scale = 2 },
        { "risen", 96, 96, "far", enter = "rise", scale = 2 }, { "risen", 124, 95, "far", enter = "rise", scale = 2 },
        { "risen", 198, 96, "far", enter = "rise", scale = 2 }, { "risen", 236, 95, "far", enter = "rise", scale = 2 },
        { "risen", 272, 96, "far", enter = "rise", scale = 2 }, { "risen", 304, 95, "far", enter = "rise", scale = 2 } },
    [90] = { mood = { 0.74, 0.8, 1 },
        { "necropolis", 70, 58, "sky", enter = "descend" } },
    [100] = { mood = { 1, 0.55, 0.52 },
        { "horizon", 160, 97, "far", enter = "fade" }, { "necropolis", 70, 58, "sky", tint = "red" } },
}
-- the decorations of levels 10, 20 ... 90 come a level early, so the new era has its level to itself
local EXTRA = {}
for l = 10, 90, 10 do
    EXTRA[l - 1] = UNLOCKS[l]
    UNLOCKS[l] = { "era", 160, 60, "none", "New era" }
end
GY.EXTRA = EXTRA
GY.ERAS = ERAS

-- per sprite: seconds per animation frame (and frame order if not 1..n)
local ANIM = {
    candle = { 0.12 }, torch = { 0.1 }, lantern = { 0.7 }, pumpkin = { 0.9 },
    cauldron = { 0.22 }, bat = { 0.12 }, wisp = { 0.25 }, ghost = { 0.45 },
    nemesis = { 0.4 }, hand = { 0.6 }, banner = { 0.4 }, chapel = { 1.6 },
    belltower = { 0.35 }, warbanner = { 0.5 }, brazier = { 0.1 }, risen = { 0.9 },
}

----------------------------------------------------------------------
-- Drawing helpers
----------------------------------------------------------------------
local function SetFrame(tex, name, frame)
    local s = ART.sprites[name]
    local f = s[frame or 1] or s[1]
    local n = ART.size
    tex:SetTexCoord(f[1] / n, (f[1] + s.w) / n, f[2] / n, (f[2] + s.h) / n)
end

local function NewTex(parent, layer, sub)
    local t = parent:CreateTexture(nil, layer or "ARTWORK", nil, sub or 0)
    -- nearest filtering keeps the pixels sharp
    if not pcall(t.SetTexture, t, TEX, nil, nil, "NEAREST") then t:SetTexture(TEX) end
    if t.SetSnapToPixelGrid then pcall(t.SetSnapToPixelGrid, t, false) end
    if t.SetTexelSnappingBias then pcall(t.SetTexelSnappingBias, t, 0) end
    return t
end

-- a sprite whose bottom centre sits at (x, y) in art pixels
local function Sprite(parent, anchor, name, x, y, layer, sub)
    local s = ART.sprites[name]
    local t = NewTex(parent, layer, sub)
    t:SetSize(s.w * PX, s.h * PX)
    t.sprite = name
    SetFrame(t, name, 1)
    if anchor then t:SetPoint("BOTTOM", anchor, "TOPLEFT", x * PX, -y * PX) end
    return t
end

local function Place(t, anchor, x, y)
    t:ClearAllPoints()
    t:SetPoint("BOTTOM", anchor, "TOPLEFT", math.floor(x + 0.5) * PX, -math.floor(y + 0.5) * PX)
end

local function PixelFont(fs, size, flags)
    if not pcall(fs.SetFont, fs, FONT, size, flags or "OUTLINE, MONOCHROME") then
        pcall(fs.SetFont, fs, FONT, size, "OUTLINE")
    end
    if fs.SetShadowOffset then fs:SetShadowOffset(PX / 2, -PX / 2) end
end

local function Hex(r, g, b) return ("|cff%02x%02x%02x"):format(r * 255, g * 255, b * 255) end

----------------------------------------------------------------------
-- Records
----------------------------------------------------------------------
local recent = {}   -- name -> { t, blow }: the last kill counted (no double counts)

local function Fill(e, info)
    if not info then return end
    if Usable(info.level) and info.level and info.level > 0 then e.lv = info.level end
    e.class = info.class or e.class
    e.classTag = info.classTag or e.classTag
    if Usable(info.guild) and type(info.guild) == "string" and info.guild ~= "" then e.guild = info.guild end
end

-- level and class of a player: HordeSense's sightings, else the history
local function InfoFor(name)
    for _, e in pairs(HS.seen) do
        if e.name and HS.SameName(e.name, name) and not e.fake and e.details then return e.details end
    end
    local db = DB()
    local list = db and db.history
    if list then
        for k = #list, math.max(1, #list - 300), -1 do
            local h = list[k]
            if h.name == name and not h.test then return h end
        end
    end
end

-- The key a player is filed under: the full name. A first name alone (an
-- honor line, the game's player cache) becomes the full name of the one
-- player around who carries it.
local function Canon(name)
    -- tidy first ("Kat-Realm" -> "Kat"), then look for the surname
    if HS.BLNorm then name = HS.BLNorm(name) or name end
    if HS.FullOf then name = HS.FullOf(name) end
    return name
end
GY.Canon = Canon

-- Graves from before 2.6.0 are filed under the first name. The first
-- player met again with that first name takes the old grave over, unless
-- its class says it was someone else; two players who shared one grave
-- cannot be told apart afterwards.
local function Adopt(db, name, info)
    if db.graves[name] or not HS.HasSurname(name) then return end
    local first = HS.First(name)
    local old = db.graves[first]
    if not old then return end
    local tag = info and info.classTag
    if old.classTag and tag and old.classTag ~= tag then return end
    db.graves[name], db.graves[first] = old, nil
    if type(db.ratingRecent) == "table" and db.ratingRecent[first] and not db.ratingRecent[name] then
        db.ratingRecent[name], db.ratingRecent[first] = db.ratingRecent[first], nil
    end
end

local function Entry(name)
    local db = GY.Data()
    local e = db.graves[name]
    if not e then
        e = { k = 0, d = 0, first = time() }
        db.graves[name] = e
    end
    e.last = time()
    local zone = GetZoneText and GetZoneText()
    if Usable(zone) and zone ~= "" then e.zone = zone end
    return e
end

-- kills you took part in: killing blows + assists
function GY.Kills(e) return (e.k or 0) + (e.a or 0) end
local function Counts(e)
    return ("|cff55ff55%d|r/|cffff5555%d|r"):format(GY.Kills(e), e.d or 0)
end
GY.Counts = Counts
function GY.Total(kills, assists) return (kills or 0) + (assists or 0) end

-- how: "killing blow" (yours or your pet's) counts as a kill; "honor",
-- "hk" and "seen" (you were in on it, the blow unknown) as an assist. A
-- killing blow right after an assist for the same player turns it into a kill.
function GY.AddKill(name, info, how)
    -- a first rating from the graveyard as it was before this fight
    if HS.Rating then HS.Rating.Get() end
    name = Canon(name)
    local db = GY.Data()
    if not db or not name or name == "?" or name == UnitName("player") then return end
    Adopt(db, name, info or InfoFor(name))
    local now = GetTime()
    local blow = how == "killing blow"
    -- the same kill can come twice, once with the full name (the kill
    -- event) and once with the first name alone (the honor line)
    if not recent[name] then
        for k, rk in pairs(recent) do
            if now - rk.t < 60 and HS.SameName(k, name) then
                if HS.HasSurname(name) then
                    -- counted under the first name a moment ago: that grave is this player's
                    Adopt(db, name, nil)
                    recent[name], recent[k] = rk, nil
                else
                    name = k
                end
                break
            end
        end
    end
    local r = recent[name]
    local e
    if r and now - r.t < 60 then
        if not blow or r.blow then return end
        -- the assist was this killing blow
        e = Entry(name)
        r.blow = true
        if (e.a or 0) > 0 then e.a = e.a - 1 db.gyAssists = math.max(0, db.gyAssists - 1) end
        e.k = (e.k or 0) + 1
        db.gyKills = db.gyKills + 1
        if HS.Rating then HS.Rating.OnUpgrade(name) end
        if GY.Debug then GY.Debug("assist on " .. name .. " was your killing blow") end
        GY.Refresh()
        return
    end
    recent[name] = { t = now, blow = blow }
    e = Entry(name)
    local before = GY.Level(GY.Total(db.gyKills, db.gyAssists))
    if blow then
        e.k = (e.k or 0) + 1
        db.gyKills = db.gyKills + 1
    else
        e.a = (e.a or 0) + 1
        db.gyAssists = db.gyAssists + 1
    end
    info = info or InfoFor(name)
    Fill(e, info)
    if HS.Rating then HS.Rating.OnKill(name, info, blow) end
    local after = GY.Level(GY.Total(db.gyKills, db.gyAssists))
    if GY.Debug then GY.Debug(("counted as %s, from %s"):format(blow and "kill" or "assist", tostring(how or "?"))) end
    if after > before then GY.LevelUp(after) end
    GY.Refresh()
end

function GY.AddDeath(name, info)
    -- a first rating from the graveyard as it was before this fight
    if HS.Rating then HS.Rating.Get() end
    name = Canon(name)
    local db = GY.Data()
    if not db or not name or name == "?" or name == UnitName("player") then return end
    Adopt(db, name, info or InfoFor(name))
    local e = Entry(name)
    e.d = (e.d or 0) + 1
    info = info or InfoFor(name)
    Fill(e, info)
    if HS.Rating then HS.Rating.OnDeath(name, info) end
    db.gyDeaths = db.gyDeaths + 1
    GY.Refresh()
end

----------------------------------------------------------------------
-- Watching for kills and deaths
----------------------------------------------------------------------
do
    local TOKENS = { "target", "focus", "mouseover" }
    local CONFIRM = 3     -- seconds dead before a kill counts (Feign Death)
    local MINE = 15       -- I targeted them this recently
    local aliveAt = {}    -- guid -> last time seen alive
    local targetAt = {}   -- guid -> last time I had them targeted
    local pending = {}    -- guid -> { at, name, info }
    local marks = {}      -- guid -> { first, last }: targeting me

    local function IsDead(unit)
        local ok, d = pcall(UnitIsDeadOrGhost, unit)
        return ok and Usable(d) and d or false
    end

    local died = {}       -- guid -> { at, name, info, mine }: enemies seen dying

    local function Debug(msg)
        if GY.debug then HS.Print("|cff88ccff[gy]|r " .. msg) end
    end
    GY.Debug = Debug

    local function Look(unit, now)
        if not UnitExists(unit) then return end
        local g = UnitGUID(unit)
        if not Usable(g) then return end
        local e = HS.seen[g]
        if not e or e.fake or not e.name or e.name == "?" then return end
        if not IsDead(unit) then
            aliveAt[g] = now
            pending[g] = nil   -- up again: it was Feign Death
            died[g] = nil
        elseif aliveAt[g] and now - aliveAt[g] < 2 then
            GY.Died(g, now)
        end
    end

    function GY.Tick(now)
        local db = DB()
        if not db or not db.gyTrack or not HS.On() then return end
        -- nobody around and nothing waiting: nothing to do
        if next(HS.seen) == nil and next(pending) == nil then return end
        now = now or GetTime()
        local t = UnitGUID("target")
        if Usable(t) and HS.seen[t] then targetAt[t] = now end
        for unit in pairs(HS.plateOwner) do Look(unit, now) end
        for i = 1, #TOKENS do Look(TOKENS[i], now) end
        for g, p in pairs(pending) do
            if now - p.at >= CONFIRM then
                pending[g] = nil
                if not (aliveAt[g] and aliveAt[g] > p.at) then GY.AddKill(p.name, p.info, "seen") end
            end
        end
        -- who is targeting me (for deaths)
        if HS.IsTargetingMe then
            for g, e in pairs(HS.seen) do
                if not e.fake and e.name and HS.IsTargetingMe(g) then
                    local m = marks[g]
                    if not m or now - m.last > 5 then m = { first = now } marks[g] = m end
                    m.last = now
                    m.name = e.name
                    m.info = e.details
                end
            end
        end
        if math.random() < 0.02 then   -- now and then: forget old entries
            for g, v in pairs(aliveAt) do if now - v > 120 then aliveAt[g] = nil end end
            for g, v in pairs(targetAt) do if now - v > 120 then targetAt[g] = nil end end
            for g, m in pairs(marks) do if now - m.last > 60 then marks[g] = nil end end
            for g, d in pairs(died) do if now - d.at > 120 then died[g] = nil end end
        end
    end
    C_Timer.NewTicker(0.25, function() HS.Safe("graveyard", GY.Tick) end)

    -- The game counted an honorable kill (PLAYER_PVP_KILLS_CHANGED) but
    -- didn't say who: the enemy we just saw die, the one I targeted first.
    function GY.CreditRecentDeath(now)
        now = now or GetTime()
        local best
        for g, d in pairs(died) do
            if not d.counted and now - d.at <= 6
                and (not best or (d.mine and not best.mine) or (d.mine == best.mine and d.at > best.at)) then
                best = d
                best.g = g
            end
        end
        if not best then Debug("honorable kill, but nobody seen dying") return end
        best.counted = true
        pending[best.g] = nil
        GY.AddKill(best.name, best.info, "hk")
    end

    -- the killing blow from the game's death recap, if this client has it
    -- and hands the values out: name and GUID of who hit last
    function GY.RecapKiller()
        local get = (C_DeathRecap and C_DeathRecap.GetRecapEvents) or DeathRecap_GetEvents
        if not get then return nil, "no death recap API" end
        local ok, events = pcall(get)
        if not ok or type(events) ~= "table" or #events == 0 then return nil, "no recap events" end
        -- the last hit from someone else (the recap also lists my own heals and the like)
        local me, myName = UnitGUID("player"), UnitName("player")
        local last, lastT
        for i, ev in ipairs(events) do
            local t = ev.timestamp
            if not Usable(t) then t = -i end   -- unknown time: keep the list order
            local g, name = ev.sourceGUID, ev.sourceName
            local mine = (Usable(g) and Usable(me) and g == me) or (Usable(name) and name == myName)
            if not mine and (not lastT or t > lastT) then last, lastT = ev, t end
        end
        if not last then return nil, "no hit from anyone else" end
        local g, name = last.sourceGUID, last.sourceName
        if not Usable(g) or not Usable(name) then return nil, "recap values are hidden" end
        if type(g) ~= "string" or type(name) ~= "string" then return nil, "recap has no source" end
        local player = g:find("^Player%-") ~= nil and GY.IsEnemyPlayer(g)
        return { guid = g, name = name, player = player, pet = g:find("^Pet%-") ~= nil }
    end

    -- without a usable death recap: the one enemy player who had me targeted
    -- in the last 6 seconds. If several did, don't guess.
    function GY.Killer(now)
        now = now or GetTime()
        local one, n = nil, 0
        for _, m in pairs(marks) do
            if now - m.last <= 6 then one, n = m, n + 1 end
        end
        if n == 1 then return one end
        if n > 1 then Debug(("%d players had you targeted: not guessing"):format(n)) end
    end

    -- a name for a player GUID: our sightings, else the game's player cache
    local function NameOf(guid)
        local e = HS.seen[guid]
        if e and e.name and e.name ~= "?" then return e.name, e.details end
        if GetPlayerInfoByGUID then
            local ok, _, _, _, _, _, name = pcall(GetPlayerInfoByGUID, guid)
            if ok and Usable(name) and type(name) == "string" and name ~= "" then return name end
        end
    end
    GY.NameOf = NameOf

    -- an enemy we know died (UNIT_DIED / UNIT_DEATH, or seen dead)
    local function Died(g, now)
        if died[g] then return end
        local e = HS.seen[g]
        if not e or e.fake or not e.name or e.name == "?" then return end
        local mine = targetAt[g] and now - targetAt[g] <= MINE
        died[g] = { at = now, name = e.name, info = e.details, mine = mine }
        Debug(("%s died (%s)"):format(e.name, mine and "you had them targeted" or "not your target"))
        if mine and not pending[g] then pending[g] = { at = now, name = e.name, info = e.details } end
    end
    GY.Died = Died

    -- "Gorzak dies, honorable kill Rank: Scout (Estimated Honor Points: 12)"
    local patterns = {}
    for _, key in ipairs({ "COMBATLOG_HONORGAIN", "COMBATLOG_HONORGAIN_NO_RANK", "COMBATLOG_HONORGAIN_EXHAUSTION1" }) do
        local s = _G[key]
        if type(s) == "string" and s:find("%%s") then
            s = s:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%%%s", "(.-)"):gsub("%%%%d", "%%d+")
            patterns[#patterns + 1] = "^" .. s
        end
    end
    patterns[#patterns + 1] = "^(.-) dies, honorable kill"
    function GY.HonorName(msg)
        if not Usable(msg) or type(msg) ~= "string" then return nil end
        for _, p in ipairs(patterns) do
            local name = msg:match(p)
            if name and name ~= "" then return name end
        end
    end

    local ev = CreateFrame("Frame")
    GY.events = ev
    ev:RegisterEvent("CHAT_MSG_COMBAT_HONOR_GAIN")
    ev:RegisterEvent("PLAYER_PVP_KILLS_CHANGED")
    ev:RegisterEvent("PLAYER_DEAD")
    -- the game's own kill events (newer engine; the combat log is closed)
    GY.hasPartyKill = pcall(ev.RegisterEvent, ev, "PARTY_KILL")
    GY.hasUnitDied = pcall(ev.RegisterEvent, ev, "UNIT_DIED") or pcall(ev.RegisterEvent, ev, "UNIT_DEATH")
    local hks       -- honorable kills this session, as last read
    local function SessionHKs()
        if not GetPVPSessionStats then return nil end
        local ok, n = pcall(GetPVPSessionStats)
        if ok and Usable(n) and type(n) == "number" then return n end
    end
    local honorAt = 0
    ev:SetScript("OnEvent", function(_, event, msg, arg2)
        local db = DB()
        if not db or not db.gyTrack or not HS.On() then return end
        if event == "PARTY_KILL" then
            -- a killing blow by me or my group: attacker GUID, victim GUID
            local attacker, victim = msg, arg2
            if not Usable(attacker) or not Usable(victim) or type(victim) ~= "string" then
                Debug("kill event with hidden names") return
            end
            local me, pet = UnitGUID("player"), UnitGUID("pet")
            local name, info = NameOf(victim)
            Debug(("kill event: %s by %s"):format(tostring(name or victim),
                attacker == me and "you" or (attacker == pet and "your pet") or "your group"))
            if not victim:find("^Player%-") or not name then return end
            if attacker ~= me and not (Usable(pet) and attacker == pet) then return end
            pending[victim] = nil
            if died[victim] then died[victim].counted = true end
            HS.Safe("graveyard", GY.AddKill, name, info, "killing blow")
        elseif event == "UNIT_DIED" or event == "UNIT_DEATH" then
            if Usable(msg) and type(msg) == "string" then Died(msg, GetTime()) end
        elseif event == "CHAT_MSG_COMBAT_HONOR_GAIN" then
            local name = GY.HonorName(msg)
            Debug("honor message: " .. (name and ("kill of " .. name) or "no name in it"))
            if not name then return end
            honorAt = GetTime()
            -- the line may give the first name alone, or with a realm: the
            -- player it means is the one we are waiting on with that name
            name = Canon(name)
            if not HS.HasSurname(name) then
                local full
                local function Try(n, skip)
                    if skip or not n or not HS.HasSurname(n) or not HS.SameName(n, name) then return end
                    if full and full ~= n then full = false elseif full == nil then full = n end
                end
                for _, p in pairs(pending) do Try(p.name) end
                for _, d in pairs(died) do Try(d.name, d.counted) end
                if full then name = full end
            end
            -- only that player's: another Kat dying in the same fight keeps theirs
            local claimed = false
            for g, p in pairs(pending) do
                if p.name == name or (not claimed and HS.SameName(p.name, name)) then pending[g] = nil claimed = true end
            end
            claimed = false
            for _, d in pairs(died) do
                if not d.counted and (d.name == name or (not claimed and HS.SameName(d.name, name))) then
                    d.counted = true
                    claimed = true
                end
            end
            HS.Safe("graveyard", GY.AddKill, name, nil, "honor")
        elseif event == "PLAYER_PVP_KILLS_CHANGED" then
            local n = SessionHKs()
            local more = n and hks and n > hks
            Debug(("honorable kills changed: %s -> %s"):format(tostring(hks), tostring(n)))
            if n then hks = n end
            if more or not n then
                -- give the honor message a moment; it names the player
                C_Timer.After(0.5, function()
                    if GetTime() - honorAt > 1 then HS.Safe("graveyard", GY.CreditRecentDeath) end
                end)
            end
        elseif event == "PLAYER_DEAD" then
            local guess = GY.Killer()
            wipe(marks)
            -- the death recap fills in a moment after dying
            C_Timer.After(1, function()
                local k, why = GY.RecapKiller()
                if k then
                    Debug(("death recap: last hit by %s (%s)"):format(k.name, k.guid:match("^(%a+)") or "?"))
                    if k.player then
                        -- our own sighting knows the full name; the recap may not
                        local e = HS.seen[k.guid]
                        local who = (e and e.name and e.name ~= "?") and e.name or k.name
                        HS.Safe("graveyard", GY.AddDeath, who, e and e.details)
                        return
                    elseif not k.pet then
                        return   -- a mob, a fall...: not a Horde player's kill
                    end
                else
                    Debug("death recap: " .. tostring(why))
                end
                -- no usable recap (or a pet): who was targeting me
                Debug("targeting guess: " .. (guess and guess.name or "nobody on you"))
                if guess then HS.Safe("graveyard", GY.AddDeath, guess.name, guess.info) end
            end)
        end
    end)
    hks = SessionHKs()

    -- /hs gy debug: say in chat what the game hands out, to see what works
    function GY.DebugToggle()
        GY.debug = not GY.debug
        HS.Print("graveyard debug " .. (GY.debug and "on" or "off"))
        if not GY.debug then return end
        local function has(v) return v and "|cff55ff55yes|r" or "|cffff5555no|r" end
        Debug("kill event (PARTY_KILL): " .. has(GY.hasPartyKill) .. ", death event: " .. has(GY.hasUnitDied))
        Debug("death recap API: " .. has((C_DeathRecap and C_DeathRecap.GetRecapEvents) or DeathRecap_GetEvents))
        Debug("honor kill counter: " .. has(SessionHKs()) .. " (" .. tostring(SessionHKs()) .. ")")
        Debug("honor message pattern: " .. (COMBATLOG_HONORGAIN and "from the game" or "English fallback"))
        local t = "target"
        if UnitExists(t) then
            local ok, d = pcall(UnitIsDeadOrGhost, t)
            Debug("target dead check: " .. (ok and (Usable(d) and tostring(d) or "hidden") or "error"))
        end
    end
end

----------------------------------------------------------------------
-- Test data: /hs test graveyard [level]
----------------------------------------------------------------------
local TEST_CLASSES = { "WARRIOR", "ROGUE", "HUNTER", "SHAMAN", "MAGE", "WARLOCK", "PRIEST", "DRUID" }
local SYL1 = { "Gor", "Zul", "Urk", "Mog", "Krag", "Taz", "Vex", "Grub", "Lok", "Drez", "Nash", "Brog", "Zig",
    "Tor", "Hras", "Mir", "Gul", "Ash", "Rok", "Tau", "Siz", "Kez", "Dron", "Zal", "Mor", "Jin", "Ug", "Nar" }
local SYL2 = { "zak", "bash", "ra", "gg", "zik", "a", "nak", "ar", "ka", "o", "vak", "ul", "rok", "gi", "mul",
    "esh", "dor", "ix", "ga", "tha", "rim", "uz" }
function GY.TestToggle(level)
    if GY.test and not level then
        GY.test = nil
        HS.Print("graveyard test data off")
    else
        level = math.max(1, math.min(MAX_LEVEL, tonumber(level) or 50))
        local total = level * level
        -- about one player for every 8 kills: a few graves early, a crowd later
        local n = math.max(3, math.min(1200, math.floor(total / 8)))
        local r = 7
        local function rnd(m) r = (r * 1103515245 + 12345) % 2147483648 return math.floor(r / 65536) % m end
        local graves, kills, assists, deaths = {}, 0, 0, 0
        local i, tries = 0, 0
        while i < n and tries < 20000 do
            tries = tries + 1
            local name = SYL1[rnd(#SYL1) + 1] .. SYL2[rnd(#SYL2) + 1]
            if i > 300 then name = name .. SYL2[rnd(#SYL2) + 1] end
            if not graves[name] then
                i = i + 1
                local tag = TEST_CLASSES[rnd(#TEST_CLASSES) + 1]
                local k = rnd(4) + (i <= 6 and 12 + rnd(30) or 0) + (i <= 30 and rnd(6) or 0)
                local a = rnd(3)
                local d = rnd(3) + (i <= 6 and rnd(8) or 0)
                kills, assists, deaths = kills + k, assists + a, deaths + d
                graves[name] = { k = k, a = a, d = d, lv = 50 + rnd(11), classTag = tag,
                    class = (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[tag]) or tag,
                    first = time() - 86400 * rnd(30), last = time() - 3600 * rnd(48), zone = "The Barrens",
                    guild = ({ "Blood Legion", "Tusk and Fang", "Dread Horde", "Orgrimmar Guard" })[rnd(6)] }
            end
        end
        local nem = next(graves)
        graves[nem].k, graves[nem].a, graves[nem].d = 1, 1, 14   -- a nemesis
        -- totals that put the graveyard at the asked level
        local scale = total / math.max(1, kills + assists)
        GY.test = { graves = graves, kills = math.floor(kills * scale + 0.5), deaths = deaths, test = true }
        GY.test.assists = total - GY.test.kills
        HS.Print(("graveyard test data on: level %d, %d graves (/hs test graveyard to turn off)"):format(level, n))
    end
    GY.visit = nil
    GY.Open(true)
    GY.Refresh()
end

-- what the window shows: a visited graveyard, the test data, or mine
local function Current()
    local v = GY.visit or GY.test
    if v then return v.graves, v.kills or 0, v.assists or 0, v.deaths or 0 end
    local db = GY.Data()
    if not db then return {}, 0, 0, 0 end
    return db.graves, db.gyKills, db.gyAssists, db.gyDeaths
end
GY.Current = Current

----------------------------------------------------------------------
-- The window (built the first time it opens)
----------------------------------------------------------------------
local win, scene, back, front, ui
local placed = {}     -- level -> texture (or list for effects)
local animated = {}   -- textures with frames or movement
local pools = { big = {}, med = {}, small = {}, dot = {} }
GY.pools = pools
local fieldLayers = {}

-- the grave's look: by how often you fought
function GY.Tier(e)
    local f = GY.Kills(e) + (e.d or 0)
    if f >= 30 then return "g_crypt" elseif f >= 15 then return "g_obelisk"
    elseif f >= 6 then return "g_head" elseif f >= 3 then return "g_small" end
    return "g_cross"
end
local function MiniTier(e)
    local f = GY.Kills(e) + (e.d or 0)
    if f >= 6 then return "m_head" elseif f >= 3 then return "m_stone" end
    return "m_cross"
end
local function ClassColor(e)
    local c = e.classTag and RAID_CLASS_COLORS and RAID_CLASS_COLORS[e.classTag]
    return c or { r = 1, g = 0.31, b = 0.25 }
end
-- what graves are made of, era by era: weathered, stone, marble, sandstone, obsidian, bone
local MATERIAL = { [0] = { 0.86, 0.76, 0.62 }, { 1, 1, 1 }, { 1, 1, 1 }, { 0.9, 0.95, 1 }, { 0.9, 0.95, 1 },
    { 1, 0.88, 0.66 }, { 1, 0.88, 0.66 }, { 0.52, 0.48, 0.68 }, { 0.52, 0.48, 0.68 }, { 1, 0.94, 0.8 },
    { 1, 0.94, 0.8 } }
function GY.Material(level)
    local m = MATERIAL[math.floor(math.min(level, 100) / 10)] or MATERIAL[0]
    return m[1], m[2], m[3]
end
-- the level badge: bronze, then silver from level 30, gold from level 70
function GY.BadgeColor(level)
    if level >= 70 then return 0.95, 0.75, 0.2, 1 end
    if level >= 30 then return 0.78, 0.8, 0.86, 1 end
    return 0.72, 0.45, 0.22, 1
end
-- the class emblem beside a grave: sword, staff, bow, daggers, totem...
local function Emblem(t, stone, e, scale)
    local s = e.classTag and ART.sprites["cl_" .. e.classTag]
    if not s then t:Hide() return end
    t:SetSize(s.w * scale, s.h * scale)
    SetFrame(t, "cl_" .. e.classTag, 1)
    t:ClearAllPoints()
    t:SetPoint("BOTTOMLEFT", stone, "BOTTOMRIGHT", -2 * scale, 0)
    t:Show()
end
local function Importance(a, b)
    local fa, fb = GY.Kills(a.e) + (a.e.d or 0), GY.Kills(b.e) + (b.e.d or 0)
    if fa ~= fb then return fa > fb end
    if (a.e.last or 0) ~= (b.e.last or 0) then return (a.e.last or 0) > (b.e.last or 0) end
    return a.name < b.name
end

local function Tooltip(self)
    local e = self.e
    if not e then return end
    self.hover = true
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    local c = ClassColor(e)
    GameTooltip:AddLine(self.who, c.r, c.g, c.b)
    if e.guild then GameTooltip:AddLine("<" .. e.guild .. ">", 0.75, 0.75, 0.75) end
    local bits = {}
    if e.lv then bits[#bits + 1] = "Level " .. e.lv end
    if e.class then bits[#bits + 1] = e.class end
    if #bits > 0 then GameTooltip:AddLine(table.concat(bits, " "), 0.8, 0.8, 0.8) end
    GameTooltip:AddDoubleLine("Killing blows", tostring(e.k or 0), 1, 1, 1, 0.33, 1, 0.33)
    GameTooltip:AddDoubleLine("Assists", tostring(e.a or 0), 1, 1, 1, 0.6, 0.9, 0.6)
    GameTooltip:AddDoubleLine("They killed you", tostring(e.d or 0), 1, 1, 1, 1, 0.33, 0.33)
    if e.last then GameTooltip:AddDoubleLine("Last fight", date("%b %d %H:%M", e.last), 1, 1, 1, 0.8, 0.8, 0.8) end
    if e.zone then GameTooltip:AddDoubleLine("Where", e.zone, 1, 1, 1, 0.8, 0.8, 0.8) end
    if (e.d or 0) > GY.Kills(e) then GameTooltip:AddLine("Nemesis: they won more often", 1, 0.3, 0.3) end
    local mine = GY.visit and GY.Data() and GY.Data().graves[self.who]
    if mine then
        GameTooltip:AddDoubleLine("You fought them too", ("%d/%d"):format(GY.Kills(mine), mine.d or 0),
            1, 0.86, 0.35, 1, 0.86, 0.35)
    end
    if HS.IsKos and HS.IsKos(self.who) then GameTooltip:AddLine("On your blacklist", 1, 0.25, 0.25) end
    if not GY.visit and not GY.test then GameTooltip:AddLine("Right-click: blacklist note", 0.5, 0.5, 0.5) end
    GameTooltip:Show()
end
local function Untip(self) self.hover = false GameTooltip:Hide() end
local function RightClick(self, button)
    if button == "RightButton" and self.who and HS.BLAskNote and not GY.test and not GY.visit then HS.BLAskNote(self.who) end
end

local function MarkerButton(parent)
    local b = CreateFrame("Button", nil, parent)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnEnter", Tooltip)
    b:SetScript("OnLeave", Untip)
    b:SetScript("OnClick", RightClick)
    return b
end

-- front row: big graves with name and kills/deaths
local function BigGrave(i)
    local b = pools.big[i]
    if b then return b end
    b = MarkerButton(fieldLayers.big)
    b:SetSize(92, 92)
    b.mound = NewTex(b, "ARTWORK", 0)
    b.mound:SetSize(ART.sprites.mound.w * PX, ART.sprites.mound.h * PX)
    b.mound:SetPoint("BOTTOM", b, "BOTTOM", 0, 26)
    b.stone = NewTex(b, "ARTWORK", 1)
    b.emblem = NewTex(b, "ARTWORK", 2)
    b.rival = Sprite(b, nil, "star_big", 0, 0, "OVERLAY", 3)
    b.rival:SetPoint("BOTTOMRIGHT", b.stone, "TOPLEFT", 6, -6)
    b.rival:Hide()
    b.ghost = NewTex(b, "OVERLAY", 2)
    b.ghost:SetSize(ART.sprites.nemesis.w * PX, ART.sprites.nemesis.h * PX)
    b.ghost.sprite = "nemesis"
    b.ghost:Hide()
    b.name = b:CreateFontString(nil, "OVERLAY")
    PixelFont(b.name, 10)
    b.name:SetPoint("BOTTOM", b, "BOTTOM", 0, 13)
    b.name:SetWidth(90)
    b.name:SetWordWrap(false)
    b.count = b:CreateFontString(nil, "OVERLAY")
    PixelFont(b.count, 10)
    b.count:SetPoint("BOTTOM", b, "BOTTOM", 0, 1)
    pools.big[i] = b
    return b
end
-- the rows behind: the same graves at half size, no labels
local function MedGrave(i)
    local b = pools.med[i]
    if b then return b end
    b = MarkerButton(fieldLayers.med)
    b.stone = NewTex(b, "ARTWORK", 1)
    b.stone:SetPoint("BOTTOM")
    b.emblem = NewTex(b, "ARTWORK", 2)
    b.rival = Sprite(b, nil, "star", 0, 0, "OVERLAY", 3)
    b.rival:SetPoint("BOTTOM", b.stone, "TOP", 0, 1)
    b.rival:Hide()
    b.ghost = NewTex(b, "OVERLAY", 2)
    b.ghost:SetSize(ART.sprites.nemesis.w, ART.sprites.nemesis.h)
    b.ghost:Hide()
    pools.med[i] = b
    return b
end
local function SmallGrave(i)
    local b = pools.small[i]
    if b then return b end
    b = MarkerButton(fieldLayers.small)
    b.stone = NewTex(b, "ARTWORK", 1)
    b.stone:SetAllPoints()
    pools.small[i] = b
    return b
end
local function Dot(i)
    local t = pools.dot[i]
    if t then return t end
    t = fieldLayers.dot:CreateTexture(nil, "ARTWORK")
    pools.dot[i] = t
    return t
end

-- The field: the players you fought most stand as big graves at the
-- front; behind them smaller graves, then tiny ones, then a sea of dots
-- running back to the fence. A young graveyard is a few big graves; a
-- big one is a crowd that fades into the distance.
local BIG_SLOTS = { 136, 184, 88, 232, 40, 280 }
local BIG_MAX = 6
local MED_ROWS = { { 160, 12, 22 }, { 147, 13, 20 } }          -- y, count, spacing
local SMALL_ROWS = { { 135, 26, 10 }, { 128, 28, 9 }, { 122, 30, 8.5 } }
local DOT_ROWS = { { 117, 3 }, { 115, 3 }, { 113, 2.6 }, { 111, 2.4 }, { 109, 2.2 }, { 107, 2 },
    { 105, 2 }, { 103, 1.8 }, { 101, 1.6 }, { 99, 1.5 } }          -- y, spacing
local FIELD_X0, FIELD_X1 = 28, 292
local function SlotsIn(count, spacing, x0, x1)
    local width = (count - 1) * spacing
    return 160 - width / 2
end

-- candles visitors lit, in front of the gate (only in your own graveyard)
function GY.ShowCandles()
    ui.candles = ui.candles or {}
    local db = DB()
    local c = (not GY.visit and not GY.test and db and db.gyCandles) or {}
    local names = {}
    for n in pairs(c) do names[#names + 1] = n end
    table.sort(names, function(x, y) return c[x] > c[y] end)
    for i = 1, GY.CANDLES do
        local b = ui.candles[i]
        if not b and names[i] then
            b = CreateFrame("Frame", nil, scene)
            b:SetFrameLevel(scene:GetFrameLevel() + 9)
            b:EnableMouse(true)
            local sp = ART.sprites.candle
            b:SetSize(sp.w * PX, sp.h * PX)
            b.tex = Sprite(b, nil, "candle", 0, 0, "ARTWORK", 0)
            b.tex:SetAllPoints()
            GY.AddAnimated(b.tex, "candle", 0, 0)
            local x = 160 + (i - (GY.CANDLES + 1) / 2) * 6
            b:SetPoint("BOTTOM", scene, "TOPLEFT", x * PX, -(104 + (i % 2)) * PX)
            b:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:AddLine("Lit by " .. (self.who or "?"), 1, 0.86, 0.35)
                GameTooltip:Show()
            end)
            b:SetScript("OnLeave", function() GameTooltip:Hide() end)
            ui.candles[i] = b
        end
        if b then
            b.who = names[i]
            b:SetShown(names[i] and true or false)
        end
    end
end

-- the six big graves: the most fought, with recent fights counting extra,
-- and one place kept for your current nemesis
function GY.FrontSix(list)
    local now = time()
    local function bonus(e)
        local age = now - (e.last or 0)
        return age < 7 * 86400 and 10 or (age < 30 * 86400 and 4 or 0)
    end
    local function fights(e) return GY.Kills(e) + (e.d or 0) end
    local cand = {}
    for i = 1, math.min(40, #list) do cand[i] = list[i] end
    table.sort(cand, function(a, b)
        local fa, fb = fights(a.e) + bonus(a.e), fights(b.e) + bonus(b.e)
        if fa ~= fb then return fa > fb end
        return Importance(a, b)
    end)
    local nem, best = nil, -1
    for _, it in ipairs(list) do
        local e = it.e
        if (e.d or 0) >= 2 and (e.d or 0) > GY.Kills(e) then
            local v = (e.d or 0) + bonus(e)
            if v > best then nem, best = it, v end
        end
    end
    local out, used = {}, {}
    for _, it in ipairs(cand) do
        if #out >= (nem and BIG_MAX - 1 or BIG_MAX) then break end
        if it ~= nem then out[#out + 1] = it used[it.name] = true end
    end
    if nem then out[#out + 1] = nem used[nem.name] = true end
    return out, used
end

function GY.Layout()
    if not win then return end
    local graves, kills, assists = Current()
    local list = {}
    for name, e in pairs(graves) do list[#list + 1] = { name = name, e = e } end
    table.sort(list, Importance)
    local mr, mg, mb = GY.Material(GY.Level(GY.Total(kills, assists)))
    local mine = GY.visit and GY.Data() and GY.Data().graves
    local six, used = GY.FrontSix(list)
    local rest = {}
    for _, it in ipairs(list) do if not used[it.name] then rest[#rest + 1] = it end end
    local idx = 1
    local seenBefore = GY.openedAt or 0
    -- big graves
    local nBig = #six
    for i = 1, nBig do
        local it, b = six[i], BigGrave(i)
        local e = it.e
        b.stone:SetVertexColor(mr, mg, mb)
        b.rival:SetShown(mine and mine[it.name] and true or false)
        b.e, b.who = e, it.name
        b:ClearAllPoints()
        b:SetPoint("BOTTOM", scene, "TOPLEFT", BIG_SLOTS[i] * PX, -188 * PX)
        local tier = GY.Tier(e)
        local sp = ART.sprites[tier]
        b.stone:SetSize(sp.w * PX, sp.h * PX)
        SetFrame(b.stone, tier, 1)
        b.stone:ClearAllPoints()
        b.stone:SetPoint("BOTTOM", b, "BOTTOM", 0, 30)
        Emblem(b.emblem, b.stone, e, PX)
        SetFrame(b.mound, ((e.last or 0) > time() - 3600) and "mound_fresh" or "mound", 1)
        b.ghost:SetShown((e.d or 0) > GY.Kills(e))
        b.ghostY = 30 + sp.h * PX - 4
        b.ghost:ClearAllPoints()
        b.ghost:SetPoint("BOTTOM", b, "BOTTOM", 10, b.ghostY)
        local c = ClassColor(e)
        b.name:SetText(Hex(c.r, c.g, c.b) .. it.name .. "|r")
        b.count:SetText(Counts(e))
        b.rise = ((e.first or 0) > seenBefore and seenBefore > 0 and not GY.test and not GY.visit) and 0 or nil
        b.dy = nil
        b:Show()
    end
    for i = nBig + 1, #pools.big do pools.big[i]:Hide() end
    list = rest
    -- medium graves
    local m = 0
    for _, row in ipairs(MED_ROWS) do
        local y, count, sp = row[1], row[2], row[3]
        local x0 = SlotsIn(count, sp)
        for k = 1, count do
            local it = list[idx]
            if not it then break end
            idx, m = idx + 1, m + 1
            local b, e = MedGrave(m), it.e
            b.e, b.who = e, it.name
            local tier = GY.Tier(e)
            local s2 = ART.sprites[tier]
            b:SetSize(s2.w, s2.h)
            b.stone:SetSize(s2.w, s2.h)
            SetFrame(b.stone, tier, 1)
            b.stone:SetVertexColor(mr, mg, mb)
            b.rival:SetShown(mine and mine[it.name] and true or false)
            Emblem(b.emblem, b.stone, e, 1)
            b.ghost:SetShown((e.d or 0) > GY.Kills(e))
            b.ghost:ClearAllPoints()
            b.ghost:SetPoint("BOTTOM", b, "TOP", 4, 0)
            b:ClearAllPoints()
            b:SetPoint("BOTTOM", scene, "TOPLEFT", (x0 + (k - 1) * sp) * PX, -y * PX)
            b:Show()
        end
    end
    for i = m + 1, #pools.med do pools.med[i]:Hide() end
    -- tiny graves
    local n = 0
    for _, row in ipairs(SMALL_ROWS) do
        local y, count, sp = row[1], row[2], row[3]
        local x0 = SlotsIn(count, sp)
        for k = 1, count do
            local it = list[idx]
            if not it then break end
            idx, n = idx + 1, n + 1
            local b, e = SmallGrave(n), it.e
            b.e, b.who = e, it.name
            local tier = MiniTier(e)
            b.stone:SetVertexColor(mr, mg, mb)
            local s3 = ART.sprites[tier]
            b:SetSize(s3.w * PX, s3.h * PX)
            SetFrame(b.stone, tier, 1)
            b:ClearAllPoints()
            b:SetPoint("BOTTOM", scene, "TOPLEFT", math.floor(x0 + (k - 1) * sp + 0.5) * PX, -y * PX)
            b:Show()
        end
    end
    for i = n + 1, #pools.small do pools.small[i]:Hide() end
    -- dots, in class colours, getting smaller toward the fence
    local d = 0
    local extra, xi = GY.visit and GY.visit.extra, 0   -- a visit: the players beyond the 250 sent, as class counts
    for r, row in ipairs(DOT_ROWS) do
        local y, sp = row[1], row[2]
        local count = math.floor((FIELD_X1 - FIELD_X0) / sp)
        local size = r <= 4 and PX or (r <= 7 and PX * 0.75 or PX * 0.5)
        local x0 = 160 - (count - 1) * sp / 2
        for k = 1, count do
            local it = list[idx]
            if not it and extra and extra[xi + 1] then
                xi = xi + 1
                it = { e = { classTag = extra[xi] } }
                idx = idx - 1
            end
            if not it then break end
            idx, d = idx + 1, d + 1
            local t = Dot(d)
            local c = ClassColor(it.e)
            local dim = 0.55 + 0.45 * (1 - r / #DOT_ROWS)
            t:SetColorTexture(c.r * dim, c.g * dim, c.b * dim, 1)
            t:SetSize(size, size)
            local jitter = ((d * 37) % 5 - 2) * 0.15
            t:ClearAllPoints()
            t:SetPoint("CENTER", scene, "TOPLEFT", (x0 + (k - 1) * sp + jitter) * PX, -(y + ((k % 2) * 0.5)) * PX)
            t:Show()
        end
    end
    for i = d + 1, #pools.dot do pools.dot[i]:Hide() end
end

----------------------------------------------------------------------
-- Kills and Killed by pages: every player as a list
----------------------------------------------------------------------
local PAGE_ROWS = 10
local ROW_H = 17
local function PageRows()
    local p = ui.page
    if p.rows then return p.rows end
    p.rows = {}
    for i = 1, PAGE_ROWS do
        local r = CreateFrame("Button", nil, p)
        r:SetHeight(ROW_H)
        r:SetPoint("TOPLEFT", 10, -28 - (i - 1) * ROW_H)
        r:SetPoint("RIGHT", p, "RIGHT", -10, 0)
        r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        r.bg = r:CreateTexture(nil, "BACKGROUND")
        r.bg:SetAllPoints()
        r.bg:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.05 or 0)
        r.hl = r:CreateTexture(nil, "HIGHLIGHT")
        r.hl:SetAllPoints()
        r.hl:SetColorTexture(1, 0.9, 0.5, 0.12)
        r.icon = NewTex(r, "ARTWORK", 0)
        r.icon:SetPoint("LEFT", 28, 0)
        r.cols = {}
        local X = { 0, 46, 230, 360, 430, 500 }
        local J = { "RIGHT", "LEFT", "LEFT", "RIGHT", "RIGHT", "RIGHT" }
        for c = 1, 6 do
            local fs = r:CreateFontString(nil, "OVERLAY")
            PixelFont(fs, 10)
            fs:SetJustifyH(J[c])
            if J[c] == "RIGHT" then
                fs:SetPoint("RIGHT", r, "LEFT", c == 1 and 22 or X[c] + 50, 0)
            else
                fs:SetPoint("LEFT", r, "LEFT", X[c], 0)
            end
            fs:SetWordWrap(false)
            if c == 2 then fs:SetWidth(180) fs:SetJustifyH("LEFT") end
            r.cols[c] = fs
        end
        r:SetScript("OnEnter", Tooltip)
        r:SetScript("OnLeave", Untip)
        r:SetScript("OnClick", RightClick)
        p.rows[i] = r
    end
    return p.rows
end

function GY.FillPage()
    if not win or ui.tab == 1 then return end
    local graves = Current()
    local list = {}
    local killsTab = ui.tab == 2
    for name, e in pairs(graves) do
        if (killsTab and GY.Kills(e) > 0) or (not killsTab and (e.d or 0) > 0) then
            list[#list + 1] = { name = name, e = e }
        end
    end
    table.sort(list, function(a, b)
        local va = killsTab and GY.Kills(a.e) or (a.e.d or 0)
        local vb = killsTab and GY.Kills(b.e) or (b.e.d or 0)
        if va ~= vb then return va > vb end
        return a.name < b.name
    end)
    local p = ui.page
    p.list = list
    local pages = math.max(1, math.ceil(#list / PAGE_ROWS))
    p.pageNo = math.max(1, math.min(p.pageNo or 1, pages))
    p.offset = (p.pageNo - 1) * PAGE_ROWS
    p.title:SetText("")
    local h = p.head
    if killsTab then
        h[3]:SetText("") h[4]:SetText("Kills") h[5]:SetText("Assists") h[6]:SetText("Deaths")
    else
        h[3]:SetText("") h[4]:SetText("Deaths") h[5]:SetText("Kills") h[6]:SetText("")
    end
    local rows = PageRows()
    for i = 1, PAGE_ROWS do
        local r, it = rows[i], list[p.offset + i]
        if it then
            local e = it.e
            r.e, r.who = e, it.name
            local c = ClassColor(e)
            local tier = MiniTier(e)
            local s4 = ART.sprites[tier]
            r.icon:SetSize(s4.w * PX, s4.h * PX)
            SetFrame(r.icon, tier, 1)
            r.cols[1]:SetText("|cff888899" .. (p.offset + i) .. "|r")
            r.cols[2]:SetText(Hex(c.r, c.g, c.b) .. it.name .. "|r"
                .. (e.guild and (" |cff999999<" .. e.guild .. ">|r") or ""))
            r.cols[3]:SetText("|cffaaaaaa" .. ((e.lv and (e.lv .. " ") or "") .. (e.class or "")) .. "|r")
            if killsTab then
                r.cols[4]:SetText("|cff55ff55" .. GY.Kills(e) .. "|r")
                r.cols[5]:SetText("|cff99dd99" .. (e.a or 0) .. "|r")
                r.cols[6]:SetText("|cffff5555" .. (e.d or 0) .. "|r")
            else
                r.cols[4]:SetText("|cffff5555" .. (e.d or 0) .. "|r")
                r.cols[5]:SetText("|cff55ff55" .. GY.Kills(e) .. "|r")
                r.cols[6]:SetText("|cffaaaaaa" .. (e.last and date("%b %d", e.last) or "") .. "|r")
            end
            r:Show()
        else
            r:Hide()
        end
    end
    p.empty:SetShown(#list == 0)
    p.empty:SetText("")
    p.pager:SetText(p.pageNo .. "/" .. pages)
    p.prev:SetShown(p.pageNo > 1)
    p.next:SetShown(p.pageNo < pages)
end
function GY.FlipPage(delta)
    local p = ui.page
    p.pageNo = (p.pageNo or 1) + delta
    GY.FillPage()
end

-- the gate: opens while the mouse is on it; a click opens the lists
local function GateTex() return placed[1] and placed[1][1] end
local function GateStep(elapsed)
    local g = GateTex()
    if not g or not ui.gateWant then return end
    ui.gateT = (ui.gateT or 0) + elapsed
    if ui.gateT < 0.07 then return end
    ui.gateT = 0
    local f = ui.gateFrame or 1
    if f == ui.gateWant then return end
    f = f + (ui.gateWant > f and 1 or -1)
    ui.gateFrame = f
    SetFrame(g, "gate", f)
end
GY.GateStep = GateStep

local function SetTab(t)
    if t ~= ui.tab and ui.page then ui.page.pageNo = 1 end
    ui.tab = t
    for _, b in ipairs(ui.tabs) do b.on:SetShown(b.tab == t) end
    local field = t == 1
    for _, f in pairs(fieldLayers) do f:SetShown(field) end
    ui.page:SetShown(not field)
    if field then GY.Layout() else GY.FillPage() end
end

----------------------------------------------------------------------
-- Decorations
----------------------------------------------------------------------
local function AddAnimated(t, kind, x, y, extra)
    t.kind, t.ax, t.ay = kind, x, y
    t.phase = (#animated * 1.7) % 6.28
    if extra then for k, v in pairs(extra) do t[k] = v end end
    animated[#animated + 1] = t
end
GY.AddAnimated = AddAnimated

-- build the decorations for every level reached (keeps the ones built)
local function BuildUnlock(l, u, made)
    local kind, x, y, layer = u[1], u[2], u[3], u[4]
    if kind == "era" then return end
    if kind == "fireflies" then
        for k = 1, 5 do
            local t = Sprite(front, nil, "firefly", 0, 0, "OVERLAY", 3)
            AddAnimated(t, "firefly", 20 + ((l * 37 + k * 61) % 280), 110 + ((l * 13 + k * 29) % 80),
                { speed = 0.3 + (k % 3) * 0.15 })
            made[#made + 1] = t
        end
    elseif kind == "fog" then
        local s = ART.sprites.fog
        for k = 0, 4 do
            local t = Sprite(back, nil, "fog", 0, 0, "OVERLAY", l == 41 and 1 or 2)
            AddAnimated(t, "fog", k * s.w, l == 41 and 100 or 108, { speed = l == 41 and 3 or -2, tile = s.w })
            t:SetAlpha(l == 41 and 0.9 or 0.7)
            made[#made + 1] = t
        end
    elseif kind == "shooting" then
        local t = Sprite(back, nil, "shooting", 0, 0, "ARTWORK", 0)
        AddAnimated(t, "shooting", 0, 0, { every = l == 58 and 11 or 7 })
        t:Hide()
        made[#made + 1] = t
    elseif kind == "bloodmoon" then
        made[#made + 1] = ui.moon
    else
        local t
        if layer == "fx" then
            t = Sprite(kind == "bat" and back or front, nil, kind, 0, 0, "OVERLAY", 1)
        elseif layer == "front" or layer == "side" then
            t = Sprite(front, front, kind, x, y, "ARTWORK", 0)
        elseif layer == "sky" then
            t = Sprite(scene, scene, kind, x, y, "BACKGROUND", -5)
        elseif layer == "far" then
            t = Sprite(scene, scene, kind, x, y, "BORDER", 0)
        else
            t = Sprite(scene, scene, kind, x, y, "ARTWORK", kind == "fence" and 0 or 1)
        end
        if layer == "fx" or ANIM[kind] or kind == "crow" or kind == "star" or kind == "star_big" then
            AddAnimated(t, kind, x, y)
        end
        made[#made + 1] = t
    end
end

-- build the decorations for every level reached (keeps the ones built)
local function Decorate(level)
    for l = 1, level do
        if not placed[l] then
            local made = {}
            BuildUnlock(l, UNLOCKS[l], made)
            if EXTRA[l] then BuildUnlock(l, EXTRA[l], made) end
            local era = ERAS[l]
            if era then
                for _, it in ipairs(era) do
                    local name, ex, ey, el = it[1], it[2], it[3], it[4]
                    local t
                    if el == "sky" then
                        t = Sprite(scene, scene, name, ex, ey, "BACKGROUND", name == "clouds" and 1 or 0)
                    elseif el == "far" then
                        t = Sprite(scene, scene, name, ex, ey, "BORDER", name == "horizon" and -1 or 1)
                    else
                        t = Sprite(scene, scene, name, ex, ey, "ARTWORK", 2)
                    end
                    if it.scale then
                        local sp = ART.sprites[name]
                        t:SetSize(sp.w * PX * it.scale, sp.h * PX * it.scale)
                    end
                    if it.tint == "red" then t:SetVertexColor(1, 0.35, 0.3) end
                    t.ex, t.ey, t.enter = ex, ey, it.enter
                    if ANIM[name] or name == "aurora" or name == "necropolis" or name == "comet"
                        or name == "bolt" or name == "clouds" then
                        AddAnimated(t, name, ex, ey)
                    end
                    if name == "bolt" then t:Hide() end
                    made[#made + 1] = t
                end
            end
            placed[l] = made
        end
    end
end

-- the sky's mood: the newest era already on show; it blends in slowly
local function EraOf(level)
    local best = 0
    for l = 10, level, 10 do
        local shown = true
        for _, t in ipairs(placed[l] or {}) do
            if t.revealAt then shown = false end
        end
        if shown then best = l end
    end
    return best
end
function GY.ApplyMood(level)
    local cur = EraOf(level)
    -- sky pieces belong to the current era only, so the skies don't pile up
    for l, e in pairs(ERAS) do
        for i, it in ipairs(e) do
            local t = placed[l] and placed[l][#placed[l] - #e + i]
            if t and it[4] == "sky" and not t.revealAt then
                if it[1] == "bolt" then t.off = l ~= cur
                else t:SetShown(l == cur and l <= level) end
            end
        end
    end
    local era = ERAS[cur]
    ui.moodTo = era and era.mood or { 1, 1, 1 }
    if not ui.moodNow then ui.moodNow = { ui.moodTo[1], ui.moodTo[2], ui.moodTo[3] } end
end
local function MoodStep(elapsed)
    local to, now = ui.moodTo, ui.moodNow
    if not to or not now then return end
    if now.done == to then return end   -- already there
    local k = math.min(1, elapsed * 0.8)
    local far = 0
    for i = 1, 3 do
        now[i] = now[i] + (to[i] - now[i]) * k
        far = math.max(far, math.abs(to[i] - now[i]))
    end
    if far < 0.002 then now[1], now[2], now[3], now.done = to[1], to[2], to[3], to end
    ui.mood:SetVertexColor(now[1], now[2], now[3])
end

local function Header()
    local graves, kills, assists, deaths = Current()
    local n = 0
    for _ in pairs(graves) do n = n + 1 end
    local total = GY.Total(kills, assists)
    local level = GY.Level(total)
    ui.level:SetText(tostring(level))
    local v = GY.visit
    -- an offline player's graveyard: the copy saved on my last visit, or
    -- only their leaderboard totals
    local whoText = v and ("%s's graveyard"):format(v.who or "?") or ""
    if v and v.when and HS.LB and HS.LB.Ago then
        whoText = whoText .. ("  |cff8c8070(%s, %s ago)|r"):format(v.totalsOnly and "offline" or "saved", HS.LB.Ago(v.when))
    end
    ui.who:SetText(whoText)
    ui.whoStrip:SetShown(v and true or false)
    -- keep the strip on screen too
    if win.SetClampRectInsets then win:SetClampRectInsets(0, 0, v and 28 - PX or 0, 0) end
    ui.visitBtn:SetShown(v and true or false)
    ui.candleBtn:SetShown(v and not v.candled and true or false)
    GY.ShowCandles()
    ui.kills.num:SetText(kills)
    ui.assists.num:SetText(assists)
    ui.deaths.num:SetText(deaths)
    ui.kda:SetText(("%.1f"):format((kills + assists) / math.max(1, deaths)))
    Decorate(level)
    -- decorations above the current level (after test mode or a visit) hide again
    for l, made in pairs(placed) do
        for _, t in ipairs(made) do
            if t ~= ui.moon then
                t:SetShown(l <= level and t.kind ~= "shooting" and t.kind ~= "bolt" and not t.revealAt)
            end
        end
    end
    -- the moon fills up toward the next era: full at every tenth level
    local step = level % 10
    local phase = step == 0 and 1 or (5 - math.floor((step - 1) / 2.25))
    ui.badgeFrame:SetColorTexture(GY.BadgeColor(level))
    -- past 100: the bone throne grows a tier every 1,000 kills
    local tiers = math.floor((total - GY.KillsFor(MAX_LEVEL)) / 1000)
    ui.throne:SetShown(total >= GY.KillsFor(MAX_LEVEL))
    ui.throneHit:SetShown(ui.throne:IsShown())
    if ui.throne:IsShown() then
        SetFrame(ui.throne, "throne", math.min(5, tiers) + 1)
        ui.throne.tiers = tiers
        ui.throneN:SetText(tiers > 5 and tiers or "")
    else
        ui.throneN:SetText("")
    end
    if level < MAX_LEVEL then
        SetFrame(ui.moon, "moon", phase)
        ui.moonGlow:SetVertexColor(1, 1, 1)
        ui.glowK = phase == 1 and 1 or 0.45
    else
        SetFrame(ui.moon, "bloodmoon", 1)
        ui.moonGlow:SetVertexColor(1, 0.3, 0.25)
        ui.glowK = 1
    end
    GY.shownLevel = level
    -- new decorations since the window last showed my graveyard: reveal them
    local db = DB()
    if db and not v and not GY.test then
        local seen = tonumber(db.gySeen) or 1
        if level > seen then GY.Reveal(seen + 1, level) end
        db.gySeen = math.max(seen, level)
    end
    if GY.visit or GY.test then ui.moodNow = nil end
    GY.ApplyMood(level)
end

-- A surprise: decorations unlocked since you last looked appear one by
-- one with a flash and sparkles, instead of being announced.
local reveals = {}
local function FlashParts()
    local f = { glow = Sprite(front, nil, "glow", 0, 0, "OVERLAY", 6), sparks = {} }
    f.glow:SetVertexColor(1, 0.95, 0.7)
    for k = 1, 6 do f.sparks[k] = Sprite(front, nil, "star_big", 0, 0, "OVERLAY", 7) end
    return f
end
function GY.Reveal(from, to)
    from = math.max(from, to - 9)   -- after a long time away, only the newest ten get the show
    local now = GetTime()
    local k = 0
    local newest
    for l = from, to do if ERAS[l] then newest = l end end
    local last = now
    for l = from, to do
        local made = placed[l]
        if made and l ~= newest then
            local u = UNLOCKS[l]
            local x, y = u[2], u[3]
            if u[1] == "fireflies" or u[1] == "fog" or u[1] == "shooting" then x, y = 160, 120 end
            if u[1] == "bloodmoon" then y = 22 end
            if ERAS[l] then x, y = ERAS[l][1][2], ERAS[l][1][3] - 10 end
            if u[1] == "era" and EXTRA[l] then x, y = EXTRA[l][2], EXTRA[l][3] end
            local at = now + 0.6 + math.min(k, 12) * 0.75
            last = at
            k = k + 1
            for _, t in ipairs(made) do
                if t ~= ui.moon then t.revealAt = at t:Hide() end
            end
            reveals[#reveals + 1] = { at = at, made = made, x = x, y = y - 8, first = k == 1 }
        end
    end
    -- the newest era gets a scene of its own, last: dim, bell, the new sky, the set piece moving in
    if newest and placed[newest] then
        local at = (k > 0 and last + 1.2) or (now + 0.6)
        for _, t in ipairs(placed[newest]) do
            if t ~= ui.moon then t.revealAt = at t:Hide() end
        end
        local it = ERAS[newest][1]
        reveals[#reveals + 1] = { at = at, made = placed[newest], x = it[2], y = it[3] - 18, full = newest }
    end
end
-- a click anywhere ends the show
function GY.SkipReveals()
    local now = GetTime()
    for _, r in ipairs(reveals) do r.at = math.min(r.at, now - 10) end
end

-- the era scene: 0-0.8 s dim, 0.8-3.2 s the set piece moves in, 3.2-4 s light comes back
local function EnterPos(t, p)
    local q = 1 - (1 - p) * (1 - p)   -- ease out
    local x, y = t.ex, t.ey
    if t.enter == "rise" then y = y + (1 - q) * 22
    elseif t.enter == "descend" then y = y - (1 - q) * 60
    elseif t.enter == "streak" then x, y = x + (1 - q) * 160, y - (1 - q) * 40 end
    Place(t, scene, x, y)
    t:SetAlpha(q)
end
local function RunScene(r, dt)
    if not r.shown then
        r.shown = true
        PlaySound(6674, "Master")   -- a bell tolls
        for _, t in ipairs(r.made) do t.entering = true end
    end
    ui.dim:Show()
    if dt < 0.8 then
        ui.dim:SetAlpha(dt / 0.8 * 0.6)
        return false
    end
    if not r.moved then
        r.moved = true
        for _, t in ipairs(r.made) do
            t.revealAt = nil
            if t ~= ui.moon and t.kind ~= "shooting" and t.kind ~= "bolt" then t:Show() end
        end
        GY.ApplyMood(GY.shownLevel or r.full)
    end
    local p = math.min(1, (dt - 0.8) / 2.4)
    for _, t in ipairs(r.made) do
        if t.ex and t ~= ui.moon then EnterPos(t, p) end
    end
    if dt < 3.2 then ui.dim:SetAlpha(0.6) return false end
    ui.dim:SetAlpha(math.max(0, 0.6 * (1 - (dt - 3.2) / 0.8)))
    if dt < 4 then return false end
    ui.dim:Hide()
    for _, t in ipairs(r.made) do
        t.entering = nil
        if t.ex and t ~= ui.moon then EnterPos(t, 1) end
    end
    -- and the usual sparkle where it landed
    r.full, r.shown, r.at, r.landed = nil, true, GetTime(), true
    r.fx = table.remove(GY.flashPool or {}) or FlashParts()
    return true
end

local function RunReveals(now)
    for i = #reveals, 1, -1 do
        local r = reveals[i]
        local dt = now - r.at
        if r.full and dt >= 0 then
            RunScene(r, dt)
        elseif dt >= 0 then
            if not r.shown then
                r.shown = true
                r.fx = table.remove(GY.flashPool or {}) or FlashParts()
                for _, t in ipairs(r.made) do
                    t.revealAt = nil
                    if t ~= ui.moon and t.kind ~= "shooting" and t.kind ~= "bolt" then t:Show() end
                end
                if r.first then PlaySound(888, "Master") end
                GY.ApplyMood(GY.shownLevel or 1)
            end
            local p = math.min(1, dt / 0.9)
            for _, t in ipairs(r.made) do
                if t ~= ui.moon and not t.kind and not r.landed then t:SetAlpha(p) end
            end
            local g = r.fx.glow
            local size = (16 + 40 * p) * PX
            g:SetSize(size, size)
            g:ClearAllPoints()
            g:SetPoint("CENTER", front, "TOPLEFT", r.x * PX, -r.y * PX)
            g:SetAlpha(1 - p)
            g:Show()
            for k, sp in ipairs(r.fx.sparks) do
                local ang = k / #r.fx.sparks * 6.283 + r.x
                local d = 4 + 22 * p
                sp:ClearAllPoints()
                sp:SetPoint("CENTER", front, "TOPLEFT", (r.x + math.cos(ang) * d) * PX, -(r.y + math.sin(ang) * d * 0.7) * PX)
                sp:SetAlpha(1 - p)
                sp:Show()
            end
            if p >= 1 then
                g:Hide()
                for _, sp in ipairs(r.fx.sparks) do sp:Hide() end
                GY.flashPool = GY.flashPool or {}
                table.insert(GY.flashPool, r.fx)
                table.remove(reveals, i)
            end
        end
    end
end

local function Animate(self, elapsed)
    GateStep(elapsed)
    local t = GetTime()
    for _, a in ipairs(animated) do
        if a.kind == "bolt" then
            local c = (t + a.phase) % 6.5
            if c < 0.35 and GY.shownLevel and GY.shownLevel >= 70 and not a.revealAt and not a.off then
                local n = math.floor((t + a.phase) / 6.5)
                if a.strike ~= n then
                    a.strike = n
                    Place(a, scene, 40 + (n * 97) % 240, a.ay)
                    ui.flash.t = ui.flash.t or 0.9
                end
                local f = (c < 0.12 or c > 0.24) and 1 or 2
                if f ~= a.frame then a.frame = f SetFrame(a, "bolt", f) end
                a:Show()
            else
                a:Hide()
            end
        elseif a.entering then
            -- the era scene moves it
        elseif a:IsShown() or a.kind == "shooting" then
            local kind, ph = a.kind, a.phase
            local an = ANIM[kind]
            local frames = #ART.sprites[a.sprite]
            if an and frames > 1 then
                local f
                if kind == "pumpkin" or kind == "lantern" then
                    f = (math.sin(t * 7 + ph) + math.sin(t * 2.3 + ph * 2) > 1.2) and 2 or 1   -- flicker
                elseif kind == "chapel" then
                    f = (math.sin(t * 0.8 + ph) > 0.3) and 2 or 1
                else
                    f = math.floor(t / an[1] + ph) % frames + 1
                end
                if f ~= a.frame then a.frame = f SetFrame(a, a.sprite, f) end
            end
            if kind == "crow" then
                local cyc = (t + ph * 3) % 6
                local f = cyc > 5.6 and 2 or (cyc > 3 and cyc < 4.2) and 3 or 1
                if f ~= a.frame then a.frame = f SetFrame(a, "crow", f) end
            elseif kind == "star" or kind == "star_big" then
                a:SetAlpha(0.55 + 0.45 * math.sin(t * 2.1 + ph * 3))
            elseif kind == "bat" then
                Place(a, back, a.ax + math.cos(t * 0.6 + ph) * 28, a.ay + math.sin(t * 1.2 + ph) * 8)
            elseif kind == "wisp" then
                Place(a, front, a.ax + math.sin(t * 0.5 + ph) * 22, a.ay + math.sin(t * 0.9 + ph * 2) * 10)
                a:SetAlpha(0.65 + 0.35 * math.sin(t * 3 + ph))
            elseif kind == "ghost" then
                Place(a, front, a.ax + math.sin(t * 0.25 + ph) * 30, a.ay + math.sin(t * 1.6 + ph) * 3)
                a:SetAlpha(0.55 + 0.25 * math.sin(t * 0.7 + ph))
            elseif kind == "firefly" then
                local s = a.speed
                Place(a, front, a.ax + math.sin(t * s + ph) * 18 + math.sin(t * s * 2.7) * 6,
                    a.ay + math.cos(t * s * 1.3 + ph) * 10)
                a:SetAlpha(math.max(0, math.sin(t * 2 + ph * 5)))
            elseif kind == "fog" then
                local x = (a.ax + t * a.speed) % (a.tile * 5) - a.tile
                Place(a, back, x + a.tile / 2, a.ay)
            elseif kind == "aurora" then
                Place(a, scene, a.ax + math.sin(t * 0.15 + ph) * 4, a.ay)
                a:SetAlpha(0.55 + 0.3 * math.sin(t * 0.7 + ph) + 0.15 * math.sin(t * 2.3))
            elseif kind == "necropolis" then
                Place(a, scene, a.ax, a.ay + math.sin(t * 0.6 + ph) * 2.5)
            elseif kind == "comet" then
                a:SetAlpha(0.8 + 0.2 * math.sin(t * 3 + ph))
            elseif kind == "clouds" then
                Place(a, scene, a.ax + math.sin(t * 0.05 + ph) * 12, a.ay)
            elseif kind == "shooting" then
                local c = (t + ph) % a.every
                if c < 1 and GY.shownLevel and GY.shownLevel >= 58 then
                    a:Show()
                    Place(a, back, 60 + c * 160 + (math.floor((t + ph) / a.every) * 53) % 120, 10 + c * 30)
                    a:SetAlpha(1 - c)
                else
                    a:Hide()
                end
            end
        end
    end
    ui.moonGlow:SetAlpha((0.55 + 0.2 * math.sin(t * 0.9)) * (ui.glowK or 1))
    MoodStep(elapsed)
    if ui.flash.t then   -- era reveal: the whole scene flashes white
        ui.flash.t = ui.flash.t + elapsed
        local a = math.max(0, 0.85 - ui.flash.t * 0.6)
        ui.flash:SetAlpha(a)
        ui.flash:SetShown(a > 0)
        if a <= 0 then ui.flash.t = nil end
    end
    if #reveals > 0 then RunReveals(t) end
    if ui.tab ~= 1 then return end
    -- big graves: nemesis ghosts bob, hovered graves lift, new graves rise
    for _, b in ipairs(pools.big) do
        if b:IsShown() then
            if b.ghost:IsShown() then
                b.ghost:SetPoint("BOTTOM", b, "BOTTOM", 10, b.ghostY + math.floor(math.sin(t * 2 + b.ghostY) * 2) * PX)
                local f = math.floor(t / 0.4) % 2 + 1
                if f ~= b.ghost.frame then b.ghost.frame = f SetFrame(b.ghost, "nemesis", f) end
            end
            local dy = 0
            if b.rise then
                b.rise = b.rise + elapsed
                local p = math.min(1, b.rise / 0.8)
                dy = -math.floor((1 - p) * 14) * PX
                b.stone:SetAlpha(p)
                if p >= 1 then b.rise = nil end
            elseif b.hover then
                dy = PX
            end
            if dy ~= b.dy then
                b.dy = dy
                b.stone:SetPoint("BOTTOM", b, "BOTTOM", 0, 30 + dy)
            end
        end
    end
    local f = math.floor(t / 0.4) % 2 + 1
    for _, b in ipairs(pools.med) do
        if b:IsShown() and b.ghost:IsShown() and b.ghost.frame ~= f then
            b.ghost.frame = f
            SetFrame(b.ghost, "nemesis", f)
        end
    end
end

----------------------------------------------------------------------
-- Building the window
----------------------------------------------------------------------
local function FlatButton(parent, w, h, text, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, h)
    local o = b:CreateTexture(nil, "BACKGROUND")
    o:SetAllPoints()
    o:SetColorTexture(0.05, 0.04, 0.08, 1)
    b.face = b:CreateTexture(nil, "BORDER")
    b.face:SetPoint("TOPLEFT", 2, -2)
    b.face:SetPoint("BOTTOMRIGHT", -2, 2)
    b.face:SetColorTexture(0.25, 0.2, 0.34, 1)
    b.on = b:CreateTexture(nil, "ARTWORK")
    b.on:SetPoint("TOPLEFT", 2, -2)
    b.on:SetPoint("BOTTOMRIGHT", -2, 2)
    b.on:SetColorTexture(0.62, 0.45, 0.12, 1)
    b.on:Hide()
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(b.face)
    hl:SetColorTexture(1, 1, 1, 0.12)
    b.text = b:CreateFontString(nil, "OVERLAY")
    PixelFont(b.text, 10)
    b.text:SetPoint("CENTER")
    b.text:SetText(text)
    b:SetScript("OnClick", onClick)
    return b
end

function GY.ApplyScale()
    local db = DB()
    if win then win:SetScale(db and tonumber(db.gyScale) or 1.2) end
end
local function Resize(step)
    local db = DB()
    if not db then return end
    db.gyScale = math.max(0.8, math.min(1.8, (tonumber(db.gyScale) or 1.2) + step))
    GY.ApplyScale()
end

local function Build()
    win = CreateFrame("Frame", "HordeSenseGraveyard", UIParent)
    GY.frame = win
    win:SetSize(SW * PX + EDGE * 2, SH * PX + HEAD + EDGE * 2)
    win:SetPoint("CENTER")
    win:SetFrameStrata("HIGH")
    win:SetClampedToScreen(true)
    win:SetMovable(true)
    win:EnableMouse(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", function(self) self:StartMoving() end)
    win:SetScript("OnMouseDown", function() GY.SkipReveals() end)
    win:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    win:EnableMouseWheel(true)
    win:SetScript("OnMouseWheel", function(_, delta)
        if IsControlKeyDown and IsControlKeyDown() then Resize(delta * 0.1) end
    end)
    win:Hide()
    if UISpecialFrames then table.insert(UISpecialFrames, "HordeSenseGraveyard") end   -- Esc closes it
    ui = { tab = 1 }
    GY.ui = ui
    GY.ApplyScale()

    -- a chunky pixel frame: dark outline, light bevel, dark panel
    local function Box(parent, inset, r, g, b, layer, sub)
        local t = parent:CreateTexture(nil, layer or "BACKGROUND", nil, sub or 0)
        t:SetPoint("TOPLEFT", inset, -inset)
        t:SetPoint("BOTTOMRIGHT", -inset, inset)
        t:SetColorTexture(r, g, b, 1)
        return t
    end
    Box(win, 0, 0.05, 0.04, 0.08, "BACKGROUND", -8)
    Box(win, PX, 0.42, 0.36, 0.52, "BACKGROUND", -7)
    Box(win, PX * 2, 0.16, 0.13, 0.22, "BACKGROUND", -6)
    Box(win, PX * 3, 0.1, 0.08, 0.14, "BACKGROUND", -5)

    -- header: level badge and the score
    local badge2 = win:CreateTexture(nil, "ARTWORK", nil, -2)
    badge2:SetSize(42, 42)
    badge2:SetPoint("TOPLEFT", EDGE + 8, -EDGE - 4)
    badge2:SetColorTexture(0.95, 0.75, 0.2, 1)
    local badge = win:CreateTexture(nil, "ARTWORK", nil, -1)
    badge:SetSize(38, 38)
    badge:SetPoint("CENTER", badge2, "CENTER")
    badge:SetColorTexture(0.32, 0.2, 0.05, 1)
    ui.badgeFrame = badge2
    ui.level = win:CreateFontString(nil, "OVERLAY")
    PixelFont(ui.level, 20)
    ui.level:SetPoint("CENTER", badge, "CENTER", 0, 0)
    ui.level:SetTextColor(1, 0.86, 0.35)

    local close = CreateFrame("Button", nil, win, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -2, -2)
    close:SetScript("OnClick", function() win:Hide() end)

    -- the score: kills, deaths, assists and the KDA ratio (kills + assists) / deaths
    local function Stat(i, sprite, r, g, b, tip)
        local btn = CreateFrame("Frame", nil, win)
        btn:SetSize(96, 36)
        btn:SetPoint("LEFT", badge2, "RIGHT", 18 + (i - 1) * 104, 0)
        local ic = NewTex(btn, "ARTWORK", 0)
        local sp = ART.sprites[sprite]
        local sc = math.min(3, 28 / sp.h)
        ic:SetSize(sp.w * sc, sp.h * sc)
        ic:SetPoint("LEFT", 6, 0)
        ic.sprite = sprite
        SetFrame(ic, sprite, 1)
        btn.icon = ic
        btn.num = btn:CreateFontString(nil, "OVERLAY")
        PixelFont(btn.num, 18)
        btn.num:SetPoint("LEFT", ic, "RIGHT", 8, 0)
        btn.num:SetTextColor(r, g, b)
        btn:EnableMouse(true)
        btn:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:AddLine(tip, r, g, b)
            GameTooltip:Show()
        end)
        btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
        return btn
    end
    ui.kills = Stat(1, "skulls", 0.4, 1, 0.4, "Kills HordeSense saw")
    ui.deaths = Stat(2, "nemesis", 1, 0.35, 0.35, "Deaths HordeSense saw")
    ui.assists = Stat(3, "hand", 0.65, 0.9, 0.65, "Assists")
    ui.kda = win:CreateFontString(nil, "OVERLAY")
    PixelFont(ui.kda, 18)
    ui.kda:SetPoint("LEFT", ui.assists, "RIGHT", 10, 0)
    ui.kda:SetTextColor(1, 0.86, 0.35)
    local kdaHit = CreateFrame("Frame", nil, win)
    kdaHit:SetAllPoints(ui.kda)
    kdaHit:EnableMouse(true)
    kdaHit:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("KDA", 1, 0.86, 0.35)
        GameTooltip:Show()
    end)
    kdaHit:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- while visiting (from the leaderboard, Leaderboard.lua): back to my own graveyard
    local visit = FlatButton(win, 70, 22, "Back", function()
        GY.visit = nil
        GY.Refresh()
    end)
    visit:SetPoint("TOPRIGHT", win, "TOPRIGHT", -EDGE - 32, -EDGE - 16)
    visit:Hide()
    ui.visitBtn = visit
    local cb = FlatButton(win, 26, 22, "", function() GY.LightCandle() end)
    cb:SetPoint("RIGHT", visit, "LEFT", -6, 0)
    local ci = Sprite(cb, nil, "candle", 0, 0, "OVERLAY", 1)
    ci:SetPoint("CENTER", 0, 0)
    cb:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("Light a candle", 1, 0.86, 0.35)
        GameTooltip:Show()
    end)
    cb:SetScript("OnLeave", function() GameTooltip:Hide() end)
    cb:Hide()
    ui.candleBtn = cb
    -- while visiting: whose graveyard it is, on its own line on top of the
    -- window (a strip in the same pixel frame)
    local strip = CreateFrame("Frame", nil, win)
    strip:SetPoint("BOTTOMLEFT", win, "TOPLEFT", 0, -PX)
    strip:SetPoint("BOTTOMRIGHT", win, "TOPRIGHT", 0, -PX)
    strip:SetHeight(28)
    Box(strip, 0, 0.05, 0.04, 0.08, "BACKGROUND", -8)
    Box(strip, PX, 0.42, 0.36, 0.52, "BACKGROUND", -7)
    Box(strip, PX * 2, 0.16, 0.13, 0.22, "BACKGROUND", -6)
    strip:Hide()
    ui.whoStrip = strip
    ui.who = strip:CreateFontString(nil, "OVERLAY")
    PixelFont(ui.who, 14)
    ui.who:SetPoint("CENTER", 0, 0)
    ui.who:SetTextColor(0.85, 0.82, 1)

    -- the scene
    scene = CreateFrame("Frame", nil, win)
    scene:SetSize(SW * PX, SH * PX)
    scene:SetPoint("TOPLEFT", EDGE, -HEAD - EDGE)
    if scene.SetClipsChildren then scene:SetClipsChildren(true) end
    local bg = NewTex(scene, "BACKGROUND", -8)
    bg:SetAllPoints()
    local n = ART.size
    bg:SetTexCoord(ART.bg[1] / n, (ART.bg[1] + ART.bg[3]) / n, ART.bg[2] / n, (ART.bg[2] + ART.bg[4]) / n)
    ui.moonGlow = Sprite(scene, nil, "glow", 0, 0, "BACKGROUND", -7)
    ui.moonGlow:SetSize(ART.sprites.glow.w * PX * 2, ART.sprites.glow.h * PX * 2)
    ui.moonGlow:SetPoint("CENTER", scene, "TOPLEFT", 262 * PX, -21 * PX)
    ui.moon = Sprite(scene, scene, "moon", 262, 32, "BACKGROUND", -6)
    -- the era's mood: a tint over the sky and the far hills
    ui.mood = scene:CreateTexture(nil, "BORDER", nil, 7)
    ui.mood:SetPoint("TOPLEFT")
    ui.mood:SetPoint("BOTTOMRIGHT", scene, "TOPRIGHT", 0, -98 * PX)
    ui.mood:SetColorTexture(1, 1, 1, 1)
    if ui.mood.SetBlendMode then ui.mood:SetBlendMode("MOD") end
    ui.flash = scene:CreateTexture(nil, "OVERLAY", nil, 7)
    ui.flash:SetAllPoints()
    ui.flash:SetColorTexture(1, 1, 1, 1)
    ui.flash:Hide()
    -- past level 100: the bone throne, between the mausoleum and the chapel
    ui.throne = Sprite(scene, scene, "throne", 118, 98, "ARTWORK", 1)
    ui.throne:Hide()
    ui.throneN = scene:CreateFontString(nil, "OVERLAY")
    PixelFont(ui.throneN, 9)
    ui.throneN:SetPoint("TOP", ui.throne, "BOTTOM", 0, 2)
    ui.throneN:SetTextColor(1, 0.86, 0.35)
    ui.throneHit = CreateFrame("Frame", nil, scene)
    ui.throneHit:SetAllPoints(ui.throne)
    ui.throneHit:EnableMouse(true)
    ui.throneHit:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(("Bone throne %d"):format((ui.throne.tiers or 0) + 1), 1, 0.86, 0.35)
        GameTooltip:Show()
    end)
    ui.throneHit:SetScript("OnLeave", function() GameTooltip:Hide() end)
    ui.throneHit:Hide()
    ui.dim = scene:CreateTexture(nil, "OVERLAY", nil, 6)
    ui.dim:SetAllPoints()
    ui.dim:SetColorTexture(0, 0, 0, 1)
    ui.dim:Hide()
    for _, p in ipairs({ { 20, 12 }, { 64, 30 }, { 104, 8 }, { 142, 26 }, { 186, 36 }, { 214, 8 }, { 300, 30 }, { 236, 52 } }) do
        local t = Sprite(scene, scene, "star", p[1], p[2], "BACKGROUND", -5)
        AddAnimated(t, "star", p[1], p[2])
    end
    local base = scene:GetFrameLevel()
    back = CreateFrame("Frame", nil, scene)       -- bats, fog, shooting stars
    back:SetAllPoints()
    back:SetFrameLevel(base + 1)
    -- the field, back to front
    for i, key in ipairs({ "dot", "small", "med", "big" }) do
        local f = CreateFrame("Frame", nil, scene)
        f:SetAllPoints()
        f:SetFrameLevel(base + 1 + i)
        fieldLayers[key] = f
    end
    front = CreateFrame("Frame", nil, scene)      -- edges, bottom row, wisps, ghosts
    front:SetAllPoints()
    front:SetFrameLevel(base + 7)
    fieldLayers.big:SetFrameLevel(base + 8)      -- names stay readable over the bottom row
    front:EnableMouse(false)
    -- the gate opens under the mouse; clicking it opens the lists
    local gs = ART.sprites.gate
    local gateBtn = CreateFrame("Button", nil, scene)
    gateBtn:SetSize(gs.w * PX, gs.h * PX)
    gateBtn:SetPoint("BOTTOM", scene, "TOPLEFT", 160 * PX, -98 * PX)
    gateBtn:SetFrameLevel(base + 9)
    gateBtn:SetScript("OnEnter", function() ui.gateWant = 3 end)
    gateBtn:SetScript("OnLeave", function() ui.gateWant = 1 end)
    gateBtn:SetScript("OnClick", function() SetTab(ui.tab == 1 and 2 or 1) end)
    ui.gateBtn = gateBtn
    -- the list pages, on a dark panel over the ground
    local p = CreateFrame("Frame", nil, scene)
    ui.page = p
    p:SetPoint("TOPLEFT", scene, "TOPLEFT", 14, -86 * PX)
    p:SetPoint("BOTTOMRIGHT", scene, "BOTTOMRIGHT", -14, 8)
    p:SetFrameLevel(base + 10)
    p:EnableMouse(true)
    p:EnableMouseWheel(true)
    p:Hide()
    local pb = p:CreateTexture(nil, "BACKGROUND")
    pb:SetAllPoints()
    pb:SetColorTexture(0.04, 0.03, 0.07, 0.88)
    local pe = p:CreateTexture(nil, "BACKGROUND", nil, -1)
    pe:SetPoint("TOPLEFT", -2, 2)
    pe:SetPoint("BOTTOMRIGHT", 2, -2)
    pe:SetColorTexture(0.42, 0.36, 0.52, 1)
    p.title = p:CreateFontString(nil, "OVERLAY")
    PixelFont(p.title, 11)
    p.title:SetPoint("TOPLEFT", 10, -6)
    p.title:SetTextColor(1, 0.85, 0.4)
    p.head = {}
    local HX = { 0, 46, 230, 360, 430, 500 }
    for c = 1, 6 do
        local fs = p:CreateFontString(nil, "OVERLAY")
        PixelFont(fs, 9)
        fs:SetTextColor(0.6, 0.6, 0.7)
        if c >= 4 then fs:SetPoint("TOPRIGHT", p, "TOPLEFT", 10 + HX[c] + 50, -20)
        else fs:SetPoint("TOPLEFT", p, "TOPLEFT", 10 + HX[c], -20) end
        p.head[c] = fs
    end
    p.head[2]:SetText("")
    p.empty = p:CreateFontString(nil, "OVERLAY")
    PixelFont(p.empty, 11)
    p.empty:SetPoint("CENTER")
    -- Kills / Killed by, and back to the graveyard
    local function PageTab(i, label, tab)
        local b = FlatButton(p, 70, 16, label, function() SetTab(tab) end)
        b:SetPoint("TOPLEFT", p, "TOPLEFT", 8 + (i - 1) * 74, -4)
        b.tab = tab
        return b
    end
    ui.tabs = { PageTab(1, "Kills", 2), PageTab(2, "Killed by", 3) }
    local backB = FlatButton(p, 50, 16, "Back", function() SetTab(1) end)
    backB:SetPoint("TOPRIGHT", p, "TOPRIGHT", -8, -4)
    ui.backBtn = backB
    -- pages: < 2/7 >, or the mouse wheel
    p.pager = p:CreateFontString(nil, "OVERLAY")
    PixelFont(p.pager, 10)
    p.pager:SetPoint("BOTTOM", p, "BOTTOM", 0, 6)
    p.pager:SetTextColor(0.75, 0.72, 0.85)
    p.prev = FlatButton(p, 22, 16, "<", function() GY.FlipPage(-1) end)
    p.prev:SetPoint("RIGHT", p.pager, "LEFT", -8, 0)
    p.next = FlatButton(p, 22, 16, ">", function() GY.FlipPage(1) end)
    p.next:SetPoint("LEFT", p.pager, "RIGHT", 8, 0)
    p:SetScript("OnMouseWheel", function(_, delta) GY.FlipPage(delta > 0 and -1 or 1) end)

    win:SetScript("OnUpdate", Animate)
    win:SetScript("OnHide", function()
        GY.openedAt = time()
        local db = DB()
        if db then db.gyOpenedAt = GY.openedAt end
    end)
end

function GY.Refresh()
    if not win or not win:IsShown() then return end
    Header()
    if ui.tab == 1 then GY.Layout() else GY.FillPage() end
end

function GY.Open(keep)
    if not win then
        Build()
        local db = DB()
        GY.openedAt = db and db.gyOpenedAt or 0
    end
    if win:IsShown() and not keep then win:Hide() return end
    win:Show()
    SetTab(ui.tab or 1)
    Header()
end
HS.OpenGraveyard = GY.Open

----------------------------------------------------------------------
-- Visiting: see the graveyard of a party member or a friend who runs
-- HordeSense. Ask with a whisper (an addon message, nothing in chat); they
-- answer with their totals and their top graves.
--   ask:    1;faction;gyq
--   answer: 1;faction;gy;id;part;parts;payload   (payload split in parts)
--           payload = kills,assists,deaths|Name~k~a~d~lv~C^Name~...
----------------------------------------------------------------------
local PREFIX = "HordeSense"
local VISIT_MAX = 250        -- graves sent (the most fought)
GY.CANDLES = 8              -- candles visitors left, kept by the gate
function GY.LightCandle()
    local v, db = GY.visit, DB()
    if not v or v.candled or not db then return end
    v.candled = true
    GY.Whisper(("1;%s;gyc"):format(db.faction), v.who)
    GY.Refresh()
end
local CHUNK = 200
local MAX_PARTS = 100        -- a full answer is 30 to 60 parts; more is not from HordeSense
local CANDLE_WINDOW = 900    -- a candle counts only from someone I showed my graveyard in the last 15 minutes
local incoming = {}          -- sender -> { id, parts, got = {} }
local asked = {}             -- who -> time asked
local shown = {}             -- who -> time I sent them my graveyard

local function Short(n) return n and n:match("^[^-]+") or n end
-- one key per player whatever the spelling: a visit to "bob" gets Bob's answer
local function Key(n) n = Short(n) return n and n:lower() end
local cache = {}             -- key -> { v = visit, t = time }: a visit seen a moment ago opens again at once
local CACHE_TIME = 60
local SAVED_MAX = 20         -- graveyards kept for when their owner is offline (db.gyVisits)

-- keep the last answer of each player I visited, so their graveyard still
-- opens when they are offline
local function SaveVisit(db, key, who, text)
    db.gyVisits = type(db.gyVisits) == "table" and db.gyVisits or {}
    local s = db.gyVisits
    s[key] = { who = who, text = text, t = time() }
    local keys = {}
    for k in pairs(s) do keys[#keys + 1] = k end
    if #keys > SAVED_MAX then
        table.sort(keys, function(x, y) return (s[x].t or 0) > (s[y].t or 0) end)
        for i = SAVED_MAX + 1, #keys do s[keys[i]] = nil end
    end
end

-- what I can show for an offline player: the saved graveyard, else a
-- bare one from their leaderboard totals. nil when I know nothing.
function GY.Offline(name)
    local db = DB()
    if not db then return nil end
    local key, who = Key(name), Short(name)
    local lbName, lb
    if type(db.lb) == "table" then
        for n, e in pairs(db.lb) do
            if type(e) == "table" and Key(n) == key then lbName, lb = n, e break end
        end
    end
    local saved = type(db.gyVisits) == "table" and db.gyVisits[key]
    if type(saved) == "table" and type(saved.text) == "string" then
        local v = GY.Parse(saved.who or who, saved.text)
        if v then
            v.when, v.who = saved.t, saved.who or who
            -- the leaderboard heard newer totals: show those
            if lb and (lb.t or 0) > (saved.t or 0) then
                v.kills, v.assists, v.deaths = lb.k or v.kills, lb.a or v.assists, lb.d or v.deaths
            end
            return v
        end
    end
    if lb then
        return { who = lbName, graves = {}, kills = lb.k or 0, assists = lb.a or 0, deaths = lb.d or 0, extra = {},
            when = lb.t, totalsOnly = true }
    end
end

local function ShowOffline(key, who)
    local v = GY.Offline(who)
    if not v then return false end
    v.candled = true    -- no candle button: a candle only counts while they are online
    GY.visit = v
    GY.Open(true)
    GY.Refresh()
    return true
end

local function Whisper(msg, to)
    return GY.Whisper(msg, to)
end
function GY.Whisper(msg, to)
    local send = C_ChatInfo and C_ChatInfo.SendAddonMessage
    if send then pcall(send, PREFIX, msg, "WHISPER", to) end
end

-- what I send when someone visits me
function GY.Payload()
    local db = GY.Data()
    local list = {}
    for name, e in pairs(db.graves) do list[#list + 1] = { name = name, e = e } end
    table.sort(list, Importance)
    local out = {}
    for i = 1, math.min(VISIT_MAX, #list) do
        local e = list[i].e
        out[#out + 1] = ("%s~%d~%d~%d~%d~%s"):format(list[i].name, e.k or 0, e.a or 0, e.d or 0, e.lv or 0,
            HS.CLASS_CODE and e.classTag and HS.CLASS_CODE[e.classTag] or "")
    end
    -- everyone beyond the ones sent, as counts per class, so the dots still show
    local per = {}
    for i = VISIT_MAX + 1, #list do
        local code = HS.CLASS_CODE and list[i].e.classTag and HS.CLASS_CODE[list[i].e.classTag]
        if code then per[code] = (per[code] or 0) + 1 end
    end
    local counts = {}
    for code, n in pairs(per) do counts[#counts + 1] = code .. n end
    table.sort(counts)
    return ("%d,%d,%d|%s|%s"):format(db.gyKills, db.gyAssists, db.gyDeaths, table.concat(out, "^"),
        table.concat(counts, ","))
end

local answered = {}   -- who asked when: a visit is a few dozen whispers, don't let anyone spam it
local ANSWER_GAP = 10       -- seconds before the same player gets another answer
local toldBusy = {}         -- key -> when I last told them my graveyard is busy

-- Split into parts of at most CHUNK bytes, never inside a UTF-8 letter:
-- names like "Ærik" would otherwise arrive as broken text.
function GY.Chunks(payload)
    local parts, i, len = {}, 1, #payload
    while i <= len do
        local j = math.min(i + CHUNK - 1, len)
        while j < len and j > i do
            local b = payload:byte(j + 1)
            if b >= 0x80 and b < 0xC0 then j = j - 1 else break end
        end
        parts[#parts + 1] = payload:sub(i, j)
        i = j + 1
    end
    return parts
end

-- One part every 0.15 s. If the game holds addon messages back (it does
-- in dungeons and raids), wait a second and send the same part again.
local function SendParts(list, to, i, tries)
    if i > #list then return end
    local send = C_ChatInfo and C_ChatInfo.SendAddonMessage
    if not send then return end
    local ok, res = pcall(send, PREFIX, list[i], "WHISPER", to)
    local held = ok and (res == 3 or res == false) and (tries or 0) < 30   -- 3: AddonMessageThrottle
    C_Timer.After(held and 1 or 0.15, function()
        if held then SendParts(list, to, i, (tries or 0) + 1) else SendParts(list, to, i + 1, 0) end
    end)
end

function GY.Answer(to)
    local db = DB()
    if not db then return end
    local now, key = GetTime(), Key(to)
    local faction = db.faction
    local busy = 0
    for n, t in pairs(answered) do
        if now - t < 10 then busy = busy + 1 elseif now - t > 60 then answered[n] = nil end
    end
    for n, t in pairs(shown) do if now - t > CANDLE_WINDOW then shown[n] = nil end end
    for n, t in pairs(toldBusy) do if now - t > ANSWER_GAP then toldBusy[n] = nil end end
    if (answered[key] and now - answered[key] < ANSWER_GAP) or busy >= 3 then
        -- still sending to them or to others: say "busy" (once in a while)
        if not toldBusy[key] then
            toldBusy[key] = now
            Whisper(("1;%s;gy;0;1;1;busy"):format(faction), to)
        end
        return
    end
    answered[key] = now
    shown[key] = now
    local parts = GY.Chunks(GY.Payload())
    while #parts > MAX_PARTS do table.remove(parts) end   -- never happens with 250 graves; cut, not refused
    local id = math.random(1000, 9999)
    local list = {}
    for i, part in ipairs(parts) do
        list[i] = ("1;%s;gy;%d;%d;%d;%s"):format(faction, id, i, #parts, part)
    end
    SendParts(list, to, 1, 0)
end

function GY.Parse(who, payload)
    local totals, body, counts = payload:match("^([^|]*)|([^|]*)|?(.*)$")
    if not totals then return nil end
    local extra = {}
    for code, n in (counts or ""):gmatch("(%a)(%d+)") do
        local tag = HS.CLASS_OF and HS.CLASS_OF[code]
        for _ = 1, math.min(tonumber(n) or 0, 1500 - #extra) do extra[#extra + 1] = tag end
    end
    local k, a, d = totals:match("^(%d+),(%d+),(%d+)$")
    local graves = {}
    for item in (body or ""):gmatch("[^%^]+") do
        local name, ek, ea, ed, lv, cl = item:match("^([^~]+)~(%d+)~(%d+)~(%d+)~(%d+)~(%a*)$")
        if name then
            local tag = HS.CLASS_OF and HS.CLASS_OF[cl]
            graves[name] = { k = tonumber(ek), a = tonumber(ea), d = tonumber(ed),
                lv = tonumber(lv) ~= 0 and tonumber(lv) or nil, classTag = tag,
                class = tag and LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[tag] or nil }
        end
    end
    return { who = who, graves = graves, kills = tonumber(k) or 0, assists = tonumber(a) or 0,
        deaths = tonumber(d) or 0, extra = extra }
end

-- from Share.lua's addon message handler (whispers included)
function GY.OnMessage(msg, channel, sender)
    local db = DB()
    if not db then return end
    local ver, faction, kind, id, part, parts, payload = strsplit(";", msg, 7)
    if ver ~= "1" or faction ~= db.faction then return end
    local who = Short(sender)
    local key = Key(sender)
    if kind == "gyq" then
        GY.Answer(sender)   -- anyone running HordeSense may visit (rate limited)
    elseif kind == "gyc" then
        -- only from someone I showed my graveyard to a moment ago
        if not (shown[key] and GetTime() - shown[key] <= CANDLE_WINDOW) then return end
        db.gyCandles = db.gyCandles or {}
        local c = db.gyCandles
        if c[who] and time() - c[who] < 3600 then return end   -- one an hour from each visitor
        c[who] = time()
        local names = {}
        for n in pairs(c) do names[#names + 1] = n end
        table.sort(names, function(x, y) return c[x] > c[y] end)
        for i = GY.CANDLES + 1, #names do c[names[i]] = nil end
        GY.Refresh()
    elseif kind == "gy" then
        if not asked[key] then return end   -- only graveyards I asked for
        part, parts = tonumber(part), tonumber(parts)
        -- whole numbers in range only: anything else would leave holes in
        -- the parts (table.concat fails on them) or grow without end
        if not part or not parts or part ~= math.floor(part) or parts ~= math.floor(parts)
            or parts < 1 or parts > MAX_PARTS or part < 1 or part > parts then return end
        if payload and #payload > CHUNK then return end
        if payload == "off" or payload == "busy" then   -- "off": older versions with sharing turned off
            asked[key] = nil
            HS.Print(("%s's graveyard is busy right now: try again in a few seconds"):format(who))
            return
        end
        local inc = incoming[key]
        if not inc or inc.id ~= id or inc.parts ~= parts then
            inc = { id = id, parts = parts, got = {}, n = 0 }
            incoming[key] = inc
        end
        asked[key] = GetTime()   -- still arriving: keep waiting
        if not inc.got[part] then inc.got[part] = payload or "" inc.n = inc.n + 1 end
        if inc.n >= inc.parts then
            incoming[key], asked[key] = nil, nil
            local text = table.concat(inc.got)
            local v = GY.Parse(who, text)
            if v then
                cache[key] = { v = v, t = GetTime() }
                SaveVisit(db, key, who, text)
                GY.visit = v
                GY.Open(true)
                GY.Refresh()
            end
        end
    end
end

local waiting = {}   -- key -> a timeout check is running
local function WaitFor(key, who)
    if waiting[key] then return end
    waiting[key] = true
    local function check()
        local t = asked[key]
        if not t then waiting[key] = nil return end
        -- 8 seconds without a word (each part that arrives resets it)
        if GetTime() - t < 7.9 then C_Timer.After(1, check) return end
        waiting[key] = nil
        local inc = incoming[key]
        asked[key], incoming[key] = nil, nil
        if inc then
            HS.Print(("%s's graveyard is busy right now: try again in a few seconds"):format(who))
        elseif GY.visit and Key(GY.visit.who) == key and GY.visit.when then
            -- no answer, the saved copy is already open: say so
            HS.Print(("%s is offline: showing their graveyard from %s ago"):format(who, HS.LB and HS.LB.Ago(GY.visit.when) or "before"))
        elseif not ShowOffline(key, who) then
            HS.Print(("%s didn't answer: they need to be online and running HordeSense"):format(who))
        end
    end
    C_Timer.After(1, check)
end

function GY.Visit(name)
    local db = DB()
    if not db or not name or name == "" then return end
    local who, key = Short(name), Key(name)
    if key == Key(UnitName("player")) or (HS.IsMe and HS.IsMe(name)) then return end
    -- just seen: open it again without asking (they only answer every few seconds)
    for n, e in pairs(cache) do if GetTime() - e.t >= CACHE_TIME then cache[n] = nil end end
    local c = cache[key]
    if c then
        GY.visit = c.v
        GY.Open(true)
        GY.Refresh()
        return
    end
    asked[key] = GetTime()
    incoming[key] = nil
    Whisper(("1;%s;gyq"):format(db.faction), name)
    -- a saved copy opens at once; a fresh answer replaces it when it comes
    if not (type(db.gyVisits) == "table" and db.gyVisits[key] and ShowOffline(key, who)) then
        HS.Print(("opening %s's graveyard..."):format(who))
    end
    WaitFor(key, who)
end

-- "No player named X is currently playing.": offline, no need to wait 8 s
do
    local f = CreateFrame("Frame")
    GY.systemWatch = f
    f:RegisterEvent("CHAT_MSG_SYSTEM")
    f:SetScript("OnEvent", function(_, _, text)
        if type(text) ~= "string" or not ERR_CHAT_PLAYER_NOT_FOUND_S then return end
        if HS.Usable and not HS.Usable(text) then return end
        local pat = "^" .. ERR_CHAT_PLAYER_NOT_FOUND_S:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%%%s", "(.+)") .. "$"
        local name = text:match(pat)
        if not name then return end
        local key = Key(name)
        if not asked[key] or incoming[key] then return end
        asked[key] = nil
        if GY.visit and Key(GY.visit.who) == key and GY.visit.when then return end
        if not ShowOffline(key, name) then
            HS.Print(("%s is offline: their graveyard opens once you have visited it while they were online"):format(Short(name)))
        end
    end)
end

do
    local f = CreateFrame("Frame")
    f:RegisterEvent("PLAYER_LOGIN")
    f:SetScript("OnEvent", function() GY.Data() end)
end

----------------------------------------------------------------------
-- Level up: a chat line, a sound and a small banner
----------------------------------------------------------------------
function GY.LevelUp(level)
    local u = UNLOCKS[level]
    PlaySound(888, "Master")   -- level up
    if not GY.toast then
        local t = CreateFrame("Frame", nil, UIParent)
        GY.toast = t
        t:SetSize(320, 46)
        t:SetPoint("TOP", UIParent, "TOP", 0, -140)
        t:SetFrameStrata("HIGH")
        local b = t:CreateTexture(nil, "BACKGROUND")
        b:SetAllPoints()
        b:SetColorTexture(0.05, 0.04, 0.08, 0.9)
        local e = t:CreateTexture(nil, "BORDER")
        e:SetPoint("TOPLEFT", 2, -2)
        e:SetPoint("BOTTOMRIGHT", -2, 2)
        e:SetColorTexture(0.16, 0.12, 0.22, 0.95)
        t.text = t:CreateFontString(nil, "OVERLAY")
        PixelFont(t.text, 12)
        t.text:SetPoint("CENTER")
        t:SetScript("OnUpdate", function(self)
            local a = GetTime() - self.at
            if a > 5 then self:Hide() return end
            self:SetAlpha(a < 0.3 and a / 0.3 or (a > 4 and 5 - a) or 1)
        end)
        t:EnableMouse(true)
        t:SetScript("OnMouseUp", function() GY.Open(true) end)
    end
    local t = GY.toast
    t.text:SetText(("|cffffd060Graveyard level %d|r"):format(level))
    t.at = GetTime()
    t:SetAlpha(0)
    t:Show()
end
