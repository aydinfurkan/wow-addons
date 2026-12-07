-- HordeSense rating: one number, like an MMR, that orders the leaderboard.
--
-- We never see an enemy's rating, so their level stands in for how strong
-- they are. Like Elo, the game first guesses my chance to win from the
-- level gap (my level minus theirs):
--     chance = 1 / (1 + 10 ^ (-gap / 6))
-- 50% at the same level, about 87% at 5 levels above them, 98% at 10.
--   kill:   + 30 * (1 - chance)   (a surprise win pays a lot)
--   death:  - 30 * chance         (losing a fight you should win costs a lot)
--   assist: half of what the kill would give
-- A hidden level (skull) counts as 10 above me; one never seen as mine.
-- Against farming: gray targets (no honor) give nothing; the same player
-- killed a 3rd or 4th time within an hour gives half, from the 5th time 0.
-- The first 10 fights count double, like placement matches.
-- Everyone starts at 1000. Ratings from before 2.5.0 are worked out once
-- from the graveyard, with my level now as the guess for my level then.

local ADDON, ns = ...
local HS = ns.HS

local R = {}
HS.Rating = R

R.START = 1000
R.K = 30
R.SPREAD = 6           -- levels for the 10x odds step
R.SKULL = 10           -- a hidden level: this many above me
R.PLACEMENT = 10       -- fights that count double
local HOUR = 3600

-- name, lowest rating, colour
R.TIERS = {
    { "Bronze", 0, { 0.8, 0.5, 0.2 } },
    { "Silver", 900, { 0.78, 0.8, 0.85 } },
    { "Gold", 1100, { 1, 0.82, 0 } },
    { "Platinum", 1300, { 0.45, 0.9, 0.85 } },
    { "Diamond", 1500, { 0.55, 0.7, 1 } },
    { "Champion", 1750, { 1, 0.45, 0.2 } },
}

function R.Tier(rating)
    if not rating then return nil end
    local t = R.TIERS[1]
    for _, x in ipairs(R.TIERS) do if rating >= x[2] then t = x end end
    return t
end

local function DB() return HS.DB and HS.DB() end
local function MyLevel()
    local ok, lv = pcall(UnitLevel, "player")
    lv = ok and HS.Usable(lv) and tonumber(lv) or nil
    return lv and lv > 0 and lv or nil
end

-- the highest level that gives no honor (classic's gray level)
function R.GrayLevel(lv)
    if lv <= 5 then return 0 end
    if lv <= 39 then return lv - math.floor(lv / 10) - 5 end
    return lv - math.floor(lv / 5) - 1
end

-- their level from what HordeSense knows: a number, "skull" or nil
local function TheirLevel(info)
    if type(info) ~= "table" then return nil end
    local lv = info.level or info.lv
    if lv == nil or not HS.Usable(lv) then return nil end
    lv = tonumber(lv)
    if not lv then return nil end
    if lv <= 0 then return "skull" end
    return lv
end
R.TheirLevel = TheirLevel

function R.Chance(gap) return 1 / (1 + 10 ^ (-gap / R.SPREAD)) end

-- points for one fight. kind: "kill", "assist" or "death". theirs: a
-- level, "skull" or nil (unknown: same as mine)
function R.Points(kind, mine, theirs)
    mine = mine or 60
    local gap
    if theirs == "skull" then gap = -R.SKULL
    elseif theirs then gap = mine - theirs
    else gap = 0 end
    if kind ~= "death" and theirs ~= "skull" and theirs and theirs <= R.GrayLevel(mine) then return 0 end
    local chance = R.Chance(gap)
    if kind == "death" then return -R.K * chance end
    local p = R.K * (1 - chance)
    if kind == "assist" then p = p / 2 end
    return p
end

-- the same player again within the hour: kills 1-2 full, 3-4 half, then 0
function R.Repeat(n)
    if n <= 2 then return 1 end
    if n <= 4 then return 0.5 end
    return 0
end

-- worked out once from the graveyard (2.5.0)
function R.Seed(db)
    local mine = MyLevel()
    local r, fights = R.START, 0
    for _, e in pairs(type(db.graves) == "table" and db.graves or {}) do
        if type(e) == "table" then
            local theirs = e.lv and tonumber(e.lv) or nil
            local k, a, d = tonumber(e.k) or 0, tonumber(e.a) or 0, tonumber(e.d) or 0
            -- kills on one player count like they all came in one hour
            local n = 0
            for _ = 1, k do n = n + 1 r = r + R.Points("kill", mine, theirs) * R.Repeat(n) end
            for _ = 1, a do n = n + 1 r = r + R.Points("assist", mine, theirs) * R.Repeat(n) end
            r = r + d * R.Points("death", mine, theirs)
            r = math.max(0, r)
            fights = fights + k + a + d
        end
    end
    db.rating, db.ratingFights = r, fights
end

local function Data()
    local db = DB()
    if not db then return nil end
    if type(db.rating) ~= "number" then R.Seed(db) end
    if type(db.ratingRecent) ~= "table" then db.ratingRecent = {} end
    return db
end

-- my rating, a whole number
function R.Get()
    local db = Data()
    return db and math.floor(db.rating + 0.5) or R.START
end

local function Add(db, p)
    if (db.ratingFights or 0) < R.PLACEMENT then p = p * 2 end
    db.rating = math.max(0, db.rating + p)
    db.ratingFights = (db.ratingFights or 0) + 1
    if HS.GY and HS.GY.Debug then HS.GY.Debug(("rating %+.1f = %d"):format(p, math.floor(db.rating + 0.5))) end
end

-- kills on this player in the last hour, this one counted
local function Again(db, name)
    local now = time()
    local list = db.ratingRecent[name] or {}
    local keep = {}
    for _, t in ipairs(list) do if now - t < HOUR then keep[#keep + 1] = t end end
    keep[#keep + 1] = now
    -- forget everyone last killed over an hour ago
    for n, l in pairs(db.ratingRecent) do
        if type(l) ~= "table" or not l[#l] or now - l[#l] >= HOUR then db.ratingRecent[n] = nil end
    end
    db.ratingRecent[name] = keep
    return #keep
end

local last = {}   -- name -> { kind, points }: the last kill, for an assist that turns into a kill

function R.OnKill(name, info, blow)
    local db = Data()
    if not db or not name then return end
    local kind = blow and "kill" or "assist"
    local w = R.Repeat(Again(db, name))
    last[name] = { info = info, w = w }
    Add(db, R.Points(kind, MyLevel(), TheirLevel(info)) * w)
end

-- the assist I counted was my killing blow: the rest of a kill's points
function R.OnUpgrade(name)
    local db = Data()
    local l = last[name]
    if not db or not l then return end
    local mine, theirs = MyLevel(), TheirLevel(l.info)
    local p = (R.Points("kill", mine, theirs) - R.Points("assist", mine, theirs)) * l.w
    if (db.ratingFights or 0) <= R.PLACEMENT then p = p * 2 end
    db.rating = math.max(0, db.rating + p)
    last[name] = nil
end

function R.OnDeath(name, info)
    local db = Data()
    if not db then return end
    Add(db, R.Points("death", MyLevel(), TheirLevel(info)))
end
